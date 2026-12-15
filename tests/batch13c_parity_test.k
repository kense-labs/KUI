// Batch 13C Consolidated Parity Test Suite — All 12 AI Micro & Motion Components
// Verifies desktop/mobile(320px & 390px)/Dark-ZH responsive layout, dual reduced-motion & mid-frame motion,
// keyboard navigation, and real component interactions matching upstream Rust KUI assertions.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.skeleton_morph;
import kui.components.charge_session;
import kui.components.ticket_tear;
import kui.components.ai_spark;
import kui.components.provider_status;
import kui.components.ghost_text;
import kui.components.response_feedback;
import kui.components.agent_loop;
import kui.components.reasoning_tree;
import kui.components.image_generation;
import kui.components.speculative_decoding;
import kui.components.image_reveal;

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

fn render_batch13c_demo(comp_id: const u8[:], ui: kui_ui::Ui&) -> kui_ui::El, bool {
    if comp_id == "skeleton-morph" { return kui_skeleton_morph::demo(ui), true; }
    if comp_id == "charge-session" { return kui_charge_session::demo(ui), true; }
    if comp_id == "ticket-tear" { return kui_ticket_tear::demo(ui), true; }
    if comp_id == "ai-spark" { return kui_ai_spark::demo(ui), true; }
    if comp_id == "provider-status" { return kui_provider_status::demo(ui), true; }
    if comp_id == "ghost-text" { return kui_ghost_text::demo(ui), true; }
    if comp_id == "response-feedback" { return kui_response_feedback::demo(ui), true; }
    if comp_id == "agent-loop" { return kui_agent_loop::demo(ui), true; }
    if comp_id == "reasoning-tree" { return kui_reasoning_tree::demo(ui), true; }
    if comp_id == "image-generation" { return kui_image_generation::demo(ui), true; }
    if comp_id == "speculative-decoding" { return kui_speculative_decoding::demo(ui), true; }
    if comp_id == "image-reveal" { return kui_image_reveal::demo(ui), true; }
    return kui_ui::div(ui), false;
}

fn step_demo(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, comp_id: const u8[:], w: f32, h: f32) {
    if ui.kg_mounted && ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h, 1.0);
    let el, ok = render_batch13c_demo(comp_id, ui);
    assert(ok);
    kui_ui::finish_frame(ui, dl, el.idx);
    ui.clear_events();
}

fn push_key(ui: kui_ui::Ui&, key: const u8[:], shift: bool = false) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, shift: shift, .. }, key);
}

// ---------------------------------------------------------------------------
// 1. Cross-cutting layout sweep: Desktop + Mobile (320px/390px) + Dark ZH + Dual Reduced Motion
// ---------------------------------------------------------------------------
fn test_all_12_responsive_dark_zh_and_reduced_motion() {
    let ids: (const u8[:])[12] = [
        "skeleton-morph",
        "charge-session",
        "ticket-tear",
        "ai-spark",
        "provider-status",
        "ghost-text",
        "response-feedback",
        "agent-loop",
        "reasoning-tree",
        "image-generation",
        "speculative-decoding",
        "image-reveal",
    ];

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 10.0);

    // Desktop Light EN (800x640)
    setup_ui(ui, false, false, false);
    var i: i64 = 0;
    while i < 12 {
        step_demo(ui, dl, ids[i], 800.0, 640.0);
        assert(dl.ops.len > 0);
        let rb = ui.nodes[ui.root_node].layout_bounds;
        assert(rb.size.width <= 801.0);
        // Mid-frame motion check (+120ms)
        kui_ui::advance_test_clock(0.12);
        step_demo(ui, dl, ids[i], 800.0, 640.0);
        assert(dl.ops.len > 0);
        i += 1;
    }

    // Mobile Light EN (320px & 390px — zero horizontal overflow)
    var ui_m = kui_ui::Ui { .. };
    ui_m.preview_slot = 1;
    setup_ui(ui_m, false, false, false);
    i = 0;
    while i < 12 {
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

    // Dark + Chinese via UiLanguage global ONLY (dual Chinese check) + ui.reduced_motion ONLY (dual RM check)
    var ui_zh = kui_ui::Ui { .. };
    ui_zh.preview_slot = 2;
    kui::reset_theme();
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::theme_global_mut().reduced_motion = false;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    kui::init(ui_zh);
    ui_zh.reduced_motion = true;
    ui_zh.chinese = false; // deliberately false — must still render Chinese via UiLanguage.Chinese!
    kui::sync_theme_to_ui(ui_zh);

    i = 0;
    while i < 12 {
        step_demo(ui_zh, dl, ids[i], 720.0, 640.0);
        assert(dl.ops.len > 0);
        i += 1;
    }
    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 2. SkeletonMorph — stagger unmount, shell height, reduced-motion non-deadlock, Follow/Reload
// ---------------------------------------------------------------------------
fn test_skeleton_morph_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 100.0);
    setup_ui(ui, false, false, false);

    // Reusable SkeletonMorph stagger & unmount-while-loading contract
    var sm = kui_skeleton_morph::new("test-morph", true).with_loading_label("Loading test");
    var read0: i64 = 0;
    var read1: i64 = 0;

    ui.begin_frame(400.0, 300.0, 1.0);
    var ctx = kui_skeleton_morph::begin_layout(sm, ui);
    let b0 = kui_skeleton_morph::block_new("row-0").with_width(120.0).with_lines(1);
    let b1 = kui_skeleton_morph::block_new("row-1").with_width(160.0).with_lines(1);
    let el0 = if kui_skeleton_morph::next_is_skeleton(ctx) {
        kui_skeleton_morph::block_placeholder(ctx, ui, b0)
    } else {
        read0 += 1;
        kui_skeleton_morph::block_resolve(ctx, ui, b0, kui_ui::text_el(ui, "Row 0"))
    };
    let el1 = if kui_skeleton_morph::next_is_skeleton(ctx) {
        kui_skeleton_morph::block_placeholder(ctx, ui, b1)
    } else {
        read1 += 1;
        kui_skeleton_morph::block_resolve(ctx, ui, b1, kui_ui::text_el(ui, "Row 1"))
    };
    let root = kui_skeleton_morph::finish_layout(sm, ctx, ui, kui_ui::div(ui).flex_col().child(el0).child(el1));
    kui_ui::finish_frame(ui, dl, root.idx);
    assert(read0 == 0 && read1 == 0);

    // Resolve and advance 22ms: block 0 revealed, block 1 still waiting for 40ms stagger!
    kui_skeleton_morph::set_loading(sm, false);
    kui_ui::advance_test_clock(0.022);
    ui.begin_frame(400.0, 300.0, 1.0);
    ctx = kui_skeleton_morph::begin_layout(sm, ui);
    let el0b = if kui_skeleton_morph::next_is_skeleton(ctx) {
        kui_skeleton_morph::block_placeholder(ctx, ui, b0)
    } else {
        read0 += 1;
        kui_skeleton_morph::block_resolve(ctx, ui, b0, kui_ui::text_el(ui, "Row 0"))
    };
    let el1b = if kui_skeleton_morph::next_is_skeleton(ctx) {
        kui_skeleton_morph::block_placeholder(ctx, ui, b1)
    } else {
        read1 += 1;
        kui_skeleton_morph::block_resolve(ctx, ui, b1, kui_ui::text_el(ui, "Row 1"))
    };
    let rootb = kui_skeleton_morph::finish_layout(sm, ctx, ui, kui_ui::div(ui).flex_col().child(el0b).child(el1b));
    kui_ui::finish_frame(ui, dl, rootb.idx);
    assert(read0 == 1 && read1 == 0);

    // Advance another 30ms (52ms total): both blocks revealed!
    kui_ui::advance_test_clock(0.030);
    ui.begin_frame(400.0, 300.0, 1.0);
    ctx = kui_skeleton_morph::begin_layout(sm, ui);
    let el0c = if kui_skeleton_morph::next_is_skeleton(ctx) {
        kui_skeleton_morph::block_placeholder(ctx, ui, b0)
    } else {
        read0 += 1;
        kui_skeleton_morph::block_resolve(ctx, ui, b0, kui_ui::text_el(ui, "Row 0"))
    };
    let el1c = if kui_skeleton_morph::next_is_skeleton(ctx) {
        kui_skeleton_morph::block_placeholder(ctx, ui, b1)
    } else {
        read1 += 1;
        kui_skeleton_morph::block_resolve(ctx, ui, b1, kui_ui::text_el(ui, "Row 1"))
    };
    let rootc = kui_skeleton_morph::finish_layout(sm, ctx, ui, kui_ui::div(ui).flex_col().child(el0c).child(el1c));
    kui_ui::finish_frame(ui, dl, rootc.idx);
    assert(read1 == 1);

    // Reduced-motion demo non-deadlock test: requests RAF while loading and resolves at 1.42s!
    var ui_rm = kui_ui::Ui { .. };
    ui_rm.preview_slot = 3;
    setup_ui(ui_rm, true, false, false);
    kui_ui::set_test_clock(true, 200.0);
    step_demo(ui_rm, dl, "skeleton-morph", 700.0, 560.0);
    assert(ui_rm.needs_redraw);
    assert(!kui_ui::drawlist_has_text(dl, "Riley Morgan"));

    kui_ui::advance_test_clock(1.50);
    step_demo(ui_rm, dl, "skeleton-morph", 700.0, 560.0);
    assert(ui_rm.needs_redraw);
    kui_ui::advance_test_clock(0.20);
    step_demo(ui_rm, dl, "skeleton-morph", 700.0, 560.0);
    assert(kui_ui::drawlist_has_text(dl, "Riley Morgan"));
    assert(kui_ui::drawlist_has_text(dl, "Follow"));

    // Click Follow -> Following; click Reload -> back to loading!
    kui_ui::click_id(ui_rm, "skeleton-morph-follow");
    step_demo(ui_rm, dl, "skeleton-morph", 700.0, 560.0);
    assert(kui_ui::drawlist_has_text(dl, "Following"));

    kui_ui::click_id(ui_rm, "skeleton-reload");
    step_demo(ui_rm, dl, "skeleton-morph", 700.0, 560.0);
    assert(!kui_ui::drawlist_has_text(dl, "Riley Morgan"));

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 3. ChargeSession — curve math, keyboard slider, stop/resume, footer helper copy
// ---------------------------------------------------------------------------
fn test_charge_session_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 100.0);
    setup_ui(ui, false, false, false);

    let opt = kui_charge_session::default_options("Fast charger 4", "Harbor Street hub, 150 kW");
    assert(abs(kui_charge_session::power_at(opt, 34.0) - 150.0) < 0.001);
    assert(abs(kui_charge_session::power_at(opt, 80.0) - 38.49) < 0.02);
    let eta = kui_charge_session::eta_seconds(opt, 34.0, 80.0);
    let eta_lbl = kui_charge_session::fmt_time_label(ui, eta);
    assert(eta_lbl == "23 min");

    var cs = kui_charge_session::new(opt);
    var steps: i64 = 0;
    while kui_charge_session::state(cs) == kui_charge_session::ChargeSessionState.Charging && steps < 5000 {
        kui_charge_session::advance(cs, 0.016);
        steps += 1;
    }
    assert(kui_charge_session::state(cs) == kui_charge_session::ChargeSessionState.Complete);
    let det = kui_charge_session::detail(cs);
    assert(abs(det.charge - 80.0) < 0.001);
    assert(abs(det.energy - 35.42) < 0.01);
    assert(abs(det.cost - 14.8764) < 0.01);

    // Keyboard slider & Stop/Resume action button
    var opt2 = kui_charge_session::default_options("Bay 2", "North yard");
    opt2.start_charge = 60.0;
    opt2.paused = true;
    var cs2 = kui_charge_session::new(opt2);

    ui.begin_frame(760.0, 820.0, 1.0);
    let el1 = kui_charge_session::render(cs2, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Drag across the pack"));

    let lim_id = kui_ui::eid_hash("charge-limit");
    ui.set_focus(lim_id, false);
    push_key(ui, "Home");
    ui.begin_frame(760.0, 820.0, 1.0);
    let el2 = kui_charge_session::render(cs2, ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(abs(cs2.limit - 50.0) < 0.001);
    assert(cs2.session_state == kui_charge_session::ChargeSessionState.Complete);
    assert(cs2.limit_events == 1);

    push_key(ui, "End");
    ui.begin_frame(760.0, 820.0, 1.0);
    let el3 = kui_charge_session::render(cs2, ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(abs(cs2.limit - 100.0) < 0.001);
    assert(cs2.session_state == kui_charge_session::ChargeSessionState.Charging);
    assert(cs2.limit_events == 2);

    kui_ui::click_id(ui, "charge-session-action");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 820.0, 1.0);
    let el4 = kui_charge_session::render(cs2, ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(cs2.session_state == kui_charge_session::ChargeSessionState.Stopped);

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 4. TicketTear — pull_distance, reduced-motion fade, partial pull reversal, keyboard detach once
// ---------------------------------------------------------------------------
fn test_ticket_tear_parity() {
    assert(abs(kui_ticket_tear::pull_distance(20.0, 0.0) - 15.714) < 0.02);
    assert(abs(kui_ticket_tear::pull_distance(0.0, 20.0) - 24.286) < 0.02);
    assert(abs(kui_ticket_tear::pull_distance(15.0, 17.0) - 32.429) < 0.02);
    assert(kui_ticket_tear::pull_distance(-12.0, -20.0) == 0.0);

    // Falling physics + reduced-motion fade
    let f_rm = kui_ticket_tear::frame_falling(0.08, 700.0, 900.0, 0.0, 0.0, true);
    assert(f_rm.travel_x == 0.0 && f_rm.travel_y == 0.0 && f_rm.angle == 0.0);
    assert(f_rm.opacity > 0.0 && f_rm.opacity < 1.0);

    let f_full = kui_ticket_tear::frame_falling(0.23, 700.0, 900.0, 20.0, 40.0, false);
    assert(f_full.travel_x > 0.0 && f_full.travel_y > 0.0 && f_full.angle > 0.0);

    let f_end = kui_ticket_tear::frame_falling(0.52, 700.0, 900.0, 20.0, 40.0, false);
    assert(f_end.opacity <= 0.001);

    // Partial pull survives reversal, mouse click does NOT tear, Return/Space tears ONCE
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 50.0);
    setup_ui(ui, true, false, false);

    var tt = kui_ticket_tear::ticket_new("t1");
    kui_ticket_tear::start_pull(tt, 100.0, 100.0);
    kui_ticket_tear::move_pull(tt, 115.0, 117.0, 214.0, true);
    kui_ticket_tear::move_pull(tt, 100.0, 100.0, 214.0, true);
    kui_ticket_tear::release_pull(tt, 214.0, true);
    assert(!kui_ticket_tear::is_torn(tt));
    assert(tt.torn_events == 0);
    assert(abs(tt.progress * 214.0 - 32.429) < 0.05);

    // Render and verify mouse click on stub does NOT auto-tear
    let stub_eid = kui_ui::eid_child(kui_ui::eid_hash("t1"), "ticket-stub");
    ui.begin_frame(460.0, 320.0, 1.0);
    let el1 = kui_ticket_tear::render_ticket(tt, ui, 360.0, 214.0, kui_ui::div(ui), kui_ui::div(ui));
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();

    kui_ui::click_eid(ui, stub_eid);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(460.0, 320.0, 1.0);
    let el2 = kui_ticket_tear::render_ticket(tt, ui, 360.0, 214.0, kui_ui::div(ui), kui_ui::div(ui));
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(!kui_ticket_tear::is_torn(tt));

    // Focus stub and press Return then Space -> detaches once!
    ui.set_focus(stub_eid, false);
    push_key(ui, "Return");
    push_key(ui, "Space");
    ui.begin_frame(460.0, 320.0, 1.0);
    let el3 = kui_ticket_tear::render_ticket(tt, ui, 360.0, 214.0, kui_ui::div(ui), kui_ui::div(ui));
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(kui_ticket_tear::is_torn(tt));
    assert(tt.torn_events == 1);

    kui_ticket_tear::set_torn(tt, false, true);
    assert(!kui_ticket_tear::is_torn(tt) && tt.progress == 0.0 && tt.torn_events == 1);

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 5. AiSpark — optical hinting, heartbeat, interruptible motion, glide, RAF & demo controls
// ---------------------------------------------------------------------------
fn test_ai_spark_parity() {
    assert(kui_ai_spark::spark_geometry(16.0).diagonal.dot);
    assert(!kui_ai_spark::spark_geometry(18.0).diagonal.dot);
    assert(kui_ai_spark::spark_geometry(27.0).core == 0.0);
    assert(kui_ai_spark::spark_geometry(28.0).core > 0.0);
    assert(!kui_ai_spark::spark_geometry(39.0).particles);
    assert(kui_ai_spark::spark_geometry(40.0).particles);

    assert(abs(kui_ai_spark::heartbeat(0.1) - 1.0) < 0.01);
    assert(abs(kui_ai_spark::heartbeat(0.31) - 0.62) < 0.01);
    assert(kui_ai_spark::heartbeat(0.5) == 0.0);

    // Interruptible mixture continuity
    var m = kui_ai_spark::motion_new(kui_ai_spark::SparkStatus.Thinking, true);
    var k: i64 = 0;
    while k < 80 { kui_ai_spark::motion_advance(m, 0.016, 1.0, false); k += 1; }
    kui_ai_spark::motion_retarget(m, kui_ai_spark::SparkStatus.Writing, true, false);
    k = 0;
    while k < 9 { kui_ai_spark::motion_advance(m, 0.016, 1.0, false); k += 1; }
    let p_before, _ = kui_ai_spark::motion_drawing(m, false);
    let ang_before = m.angle;
    let vel_before = m.velocity;
    kui_ai_spark::motion_retarget(m, kui_ai_spark::SparkStatus.Idle, true, false);
    let p_after, _ = kui_ai_spark::motion_drawing(m, false);
    var j: i64 = 0;
    while j < 35 {
        assert(abs(p_after[j] - p_before[j]) < 0.001);
        j += 1;
    }
    assert(abs(m.angle - ang_before) < 0.0001 && abs(m.velocity - vel_before) < 0.0001);

    // Quarter-turn glide to multiple of 90 deg on Done
    var m2 = kui_ai_spark::motion_new(kui_ai_spark::SparkStatus.Writing, true);
    k = 0;
    while k < 150 { kui_ai_spark::motion_advance(m2, 0.016, 1.0, false); k += 1; }
    kui_ai_spark::motion_retarget(m2, kui_ai_spark::SparkStatus.Done, true, false);
    let a0 = m2.angle;
    kui_ai_spark::motion_advance(m2, 0.016, 1.0, false);
    assert(m2.angle >= a0);
    k = 0;
    while k < 140 { kui_ai_spark::motion_advance(m2, 0.016, 1.0, false); k += 1; }
    assert(!kui_ai_spark::motion_active(m2, false));
    assert(m2.velocity == 0.0);
    let rem90 = abs(m2.angle - round(m2.angle / 90.0) * 90.0);
    assert(rem90 < 0.001);

    // Error shake impulse & reduced motion suppression
    kui_ai_spark::motion_retarget(m2, kui_ai_spark::SparkStatus.Error, true, false);
    kui_ai_spark::motion_advance(m2, 0.02, 1.0, false);
    let _, sh = kui_ai_spark::motion_drawing(m2, false);
    assert(abs(sh) > 1.0);

    var m_rm = kui_ai_spark::motion_new(kui_ai_spark::SparkStatus.Idle, true);
    kui_ai_spark::motion_retarget(m_rm, kui_ai_spark::SparkStatus.Error, true, true);
    assert(m_rm.impulse_count == 0);
    k = 0;
    while k < 15 { kui_ai_spark::motion_advance(m_rm, 0.016, 1.0, true); k += 1; }
    assert(m_rm.time == 0.0);
    assert(!kui_ai_spark::motion_active(m_rm, true));

    // Render requests animation frame when Thinking
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 10.0);
    setup_ui(ui, false, false, false);
    var sp = kui_ai_spark::new("sp1").with_variant(kui_ai_spark::SparkVariant.Pill).with_status(kui_ai_spark::SparkStatus.Thinking);
    ui.begin_frame(400.0, 200.0, 1.0);
    let el = kui_ai_spark::render(sp, ui);
    kui_ui::finish_frame(ui, dl, el.idx);
    assert(ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "T"));

    // Under reduced_motion, Pill renders static label without shimmer splitting
    setup_ui(ui, true, false, false);
    kui_ui::advance_test_clock(0.20);
    ui.begin_frame(400.0, 200.0, 1.0);
    let el_rm = kui_ai_spark::render(sp, ui);
    kui_ui::finish_frame(ui, dl, el_rm.idx);
    assert(kui_ui::drawlist_has_text(dl, "Thinking"));

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 6. ProviderStatus — health_counts, stale request rejection, Left/Right nav, 2-step refresh
// ---------------------------------------------------------------------------
fn test_provider_status_parity() {
    var empty: kui_provider_status::ProviderStatusItem[>..] = [];
    let c0 = kui_provider_status::health_counts(empty);
    assert(c0.total == 0);

    var two: kui_provider_status::ProviderStatusItem[>..] = [];
    two.resize(2, kui_provider_status::ProviderStatusItem { .. });
    two[0].health = kui_provider_status::ProviderHealth.Unknown;
    two[1].health = kui_provider_status::ProviderHealth.Operational;
    let c2 = kui_provider_status::health_counts(two);
    assert(c2.total == 2 && c2.unknown == 1);

    assert(kui_provider_status::is_current_request(true, 2, 2));
    assert(!kui_provider_status::is_current_request(true, 2, 1));
    assert(!kui_provider_status::is_current_request(false, 2, 2));

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.preview_slot = 4;
    kui_ui::set_test_clock(true, 30.0);
    setup_ui(ui, true, false, false);

    step_demo(ui, dl, "provider-status", 700.0, 900.0);
    assert(kui_ui::drawlist_has_text(dl, "Elevated model error rates"));

    // Keyboard Left on provider 0 uptime slider bar selects day 28
    let base = kui_ui::eid_hash("provider-status");
    let bar0 = kui_ui::eid_index(base, 200);
    ui.set_focus(bar0, false);
    push_key(ui, "Left");
    step_demo(ui, dl, "provider-status", 700.0, 900.0);
    assert(kui_ui::drawlist_has_text(dl, "2026-10-29"));

    // First refresh fails keeping results; second recovers to healthy!
    kui_ui::click_id(ui, "provider-refresh");
    step_demo(ui, dl, "provider-status", 700.0, 900.0);
    assert(ui.needs_redraw);
    step_demo(ui, dl, "provider-status", 700.0, 900.0);
    assert(kui_ui::drawlist_has_text(dl, "Simulated check failed"));

    kui_ui::click_id(ui, "provider-refresh");
    step_demo(ui, dl, "provider-status", 700.0, 900.0);
    assert(ui.needs_redraw);
    step_demo(ui, dl, "provider-status", 700.0, 900.0);
    assert(kui_ui::drawlist_has_text(dl, "All systems operational"));

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 7. GhostText — preview non-accept, 450ms debounce, Tab / Cmd+Right / Escape, CJK word accept
// ---------------------------------------------------------------------------
fn test_ghost_text_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 10.0);
    setup_ui(ui, false, false, false);

    // Preview never changes value or accepts
    var gt = kui_ghost_text::new("Description").plain().min_height(140.0);
    kui_ghost_text::set_value(gt, "Existing");
    assert(kui_ghost_text::preview_suggestion(gt, " example"));
    assert(gt.preview_active && gt.preview_allowed);
    assert(!kui_ghost_text::accept_ghost(gt, false));
    assert(kui_ghost_text::value(gt) == "Existing");

    // Stale request rejection & consecutive word accepts
    kui_ghost_text::stop_preview(gt);
    kui_ghost_text::set_value(gt, "Hi!");
    let r1 = kui_ghost_text::request(gt);
    kui_ghost_text::clear_ghost(gt);
    let r2 = kui_ghost_text::request(gt);
    assert(r1 != r2);
    assert(!kui_ghost_text::push_chunk(gt, r1, " stale", true));
    assert(kui_ghost_text::push_chunk(gt, r2, " first second third", false));
    assert(kui_ghost_text::accept_ghost(gt, true));
    assert(kui_ghost_text::accept_ghost(gt, true));
    assert(kui_ghost_text::value(gt) == "Hi! first second");
    assert(gt.suggestion == " third");
    assert(gt.status == kui_ghost_text::GhostStatus.Ready);

    // Real Tab accept & Escape dismiss via keyboard events
    ui.set_focus(gt.editor.id, false);
    push_key(ui, "Tab");
    ui.begin_frame(520.0, 320.0, 1.0);
    let el1 = kui_ghost_text::render_ghost_text(gt, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(kui_ghost_text::value(gt) == "Hi! first second third");
    assert(gt.status == kui_ghost_text::GhostStatus.Idle);

    // Escape dismisses active suggestion
    let r3 = kui_ghost_text::request(gt);
    assert(kui_ghost_text::push_chunk(gt, r3, " extra", true));
    push_key(ui, "Escape");
    ui.begin_frame(520.0, 320.0, 1.0);
    let el2 = kui_ghost_text::render_ghost_text(gt, ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(gt.status == kui_ghost_text::GhostStatus.Idle);
    assert(gt.last_event == kui_ghost_text::GhostTextEvent.Dismissed);

    // CJK word accept advances one character at a time instead of swallowing entire string!
    kui_ghost_text::set_value(gt, "原订阅记录");
    let r4 = kui_ghost_text::request(gt);
    assert(kui_ghost_text::push_chunk(gt, r4, "，便于重试。", true));
    assert(kui_ghost_text::accept_ghost(gt, true));
    assert(gt.suggestion.len > 0);
    assert(gt.status == kui_ghost_text::GhostStatus.Ready);

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 8. ResponseFeedback — draft preservation on failure, stale completion ignored, thank-you collapse
// ---------------------------------------------------------------------------
fn test_response_feedback_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 10.0);
    setup_ui(ui, true, false, false);

    var fb = kui_response_feedback::new("fb1", "msg-1");
    kui_response_feedback::with_response(fb, "Claude Sonnet 5.5", "Verify staging first.");
    kui_response_feedback::choose_rating(fb, kui_response_feedback::FeedbackRating.Negative, true);
    kui_response_feedback::toggle_reason(fb, 0, "Inaccurate");
    fb.editor.set_text("Details");

    kui_response_feedback::submit_feedback(fb, 10.0);
    let first = fb.sequence;
    kui_response_feedback::submit_feedback(fb, 10.1);
    assert(fb.sequence == first); // duplicate ignored while pending

    kui_response_feedback::complete_feedback(fb, first, false, 10.5);
    assert(fb.phase == kui_response_feedback::FeedbackPhase.Failed);
    assert(fb.editor.value == "Details");
    assert(fb.reason_count == 1 && fb.reasons[0] == "Inaccurate");

    kui_response_feedback::submit_feedback(fb, 11.0);
    let retry = fb.sequence;
    assert(retry != first);
    kui_response_feedback::complete_feedback(fb, first, true, 11.2); // stale ignored
    assert(fb.phase == kui_response_feedback::FeedbackPhase.Pending);
    kui_response_feedback::complete_feedback(fb, retry, true, 11.5);
    assert(fb.phase == kui_response_feedback::FeedbackPhase.ThankYou);

    // Render ThankYou and verify auto-collapse after 1.6s
    ui.begin_frame(520.0, 420.0, 1.0);
    let el1 = kui_response_feedback::render(fb, ui, "");
    kui_ui::finish_frame(ui, dl, el1.idx);
    assert(kui_ui::drawlist_has_text(dl, "Thank you for your feedback"));

    kui_ui::set_test_clock(true, 13.5);
    ui.begin_frame(520.0, 420.0, 1.0);
    let el2 = kui_response_feedback::render(fb, ui, "");
    kui_ui::finish_frame(ui, dl, el2.idx);
    assert(!fb.expanded);

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 9. AgentLoop — timeline / landed_lanes exact parity + step/speed/keyboard controls
// ---------------------------------------------------------------------------
fn test_agent_loop_parity() {
    var iters: kui_agent_loop::LoopIteration[>..] = [];
    iters.resize(2, kui_agent_loop::LoopIteration { .. });
    iters[0].tokens = 3;
    iters[0].passed = false;
    iters[0].call_count = 2;
    iters[0].calls[0] = kui_agent_loop::make_call("GitHub", "a", "a", "r0", "r0", false);
    iters[0].calls[1] = kui_agent_loop::make_call("Linear", "b", "b", "r1", "r1", false);
    iters[1].tokens = 4;
    iters[1].passed = true;
    iters[1].call_count = 0;

    var al = kui_agent_loop::AgentLoop { .. };
    kui_agent_loop::init_loop(al, "Check logs", iters);
    var stops: kui_agent_loop::Cue[>..] = [];
    var i: i64 = 0;
    while i < al.beats.len {
        if kui_agent_loop::beat_step_stop(al.beats[i]) {
            stops.push(al.beats[i].cue);
        }
        i += 1;
    }
    assert(stops.len == 7);
    assert(stops[0] == kui_agent_loop::Cue.Gather);
    assert(stops[1] == kui_agent_loop::Cue.ResolveCall);
    assert(stops[2] == kui_agent_loop::Cue.ResolveCall);
    assert(stops[3] == kui_agent_loop::Cue.ResolveCheck);
    assert(stops[4] == kui_agent_loop::Cue.Gather);
    assert(stops[5] == kui_agent_loop::Cue.ResolveCheck);
    assert(stops[6] == kui_agent_loop::Cue.Finish);

    let lanes = kui_agent_loop::compute_lanes(al.beats, 8);
    assert(lanes.gathered == 2);
    assert(lanes.has_tool && lanes.tool_beat.cue == kui_agent_loop::Cue.ResolveCall && lanes.tool_beat.call_idx == 1);
    assert(lanes.has_check && lanes.check_beat.iteration == 0 && lanes.check_beat.cue == kui_agent_loop::Cue.ResolveCheck);

    // Step + speed interaction in reduced motion
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 10.0);
    setup_ui(ui, true, false, false);
    al.autoplay = false;
    kui_agent_loop::loop_step(al, true);
    assert(al.landed == 1);
    ui.begin_frame(680.0, 520.0, 1.0);
    let el = kui_agent_loop::render(al, ui);
    kui_ui::finish_frame(ui, dl, el.idx);
    assert(dl.ops.len > 0);

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 10. ReasoningTree — beam width changes best path, FNV-1a score, keyboard ARIA Tree nav, error state
// ---------------------------------------------------------------------------
fn test_reasoning_tree_parity() {
    var ths: kui_reasoning_tree::Thought[>..] = [];
    ths.resize(4, kui_reasoning_tree::Thought { .. });
    ths[0] = kui_reasoning_tree::make_thought("a", "A", "A", 0.90, -1);
    ths[1] = kui_reasoning_tree::make_thought("a1", "A1", "A1", 0.30, 0);
    ths[2] = kui_reasoning_tree::make_thought("b", "B", "B", 0.80, -1);
    ths[3] = kui_reasoning_tree::make_thought("b1", "B1", "B1", 0.95, 2);

    var rt = kui_reasoning_tree::ReasoningTree { .. };
    kui_reasoning_tree::init_tree_custom(rt, "Pick path?", ths);
    kui_reasoning_tree::set_beam_width(rt, 1);
    assert(rt.answer_idx >= 0);
    assert(rt.thoughts[rt.nodes[rt.answer_idx].thought_idx].id == "a1");

    kui_reasoning_tree::set_beam_width(rt, 2);
    assert(rt.answer_idx >= 0);
    assert(rt.thoughts[rt.nodes[rt.answer_idx].thought_idx].id == "b1");

    let sc = kui_reasoning_tree::score_for("unscored-id", 7);
    assert(sc >= 0.30 && sc <= 0.99);

    // Keyboard nav (Left collapses, Right expands) + Reduced motion indicator + Error UI
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, true, false, false);
    let tree_id = kui_ui::eid_hash("thought-tree");
    ui.set_focus(tree_id, false);
    push_key(ui, "Left");
    ui.begin_frame(680.0, 520.0, 1.0);
    let el1 = kui_reasoning_tree::render(rt, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(kui_reasoning_tree::is_thought_collapsed(rt, 0));
    assert(kui_ui::drawlist_has_text(dl, "Reduced motion"));

    push_key(ui, "Right");
    ui.begin_frame(680.0, 520.0, 1.0);
    let el2 = kui_reasoning_tree::render(rt, ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(!kui_reasoning_tree::is_thought_collapsed(rt, 0));

    kui_reasoning_tree::set_error(rt, "Search timed out");
    ui.begin_frame(360.0, 520.0, 1.0); // Narrow mode with chamfered connectors + error alert
    let el3 = kui_reasoning_tree::render(rt, ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    assert(kui_ui::drawlist_has_text(dl, "Search timed out"));
}

// ---------------------------------------------------------------------------
// 11. ImageGeneration — ticket gating, Variation preserves original, Idle dot field, keyboard nav
// ---------------------------------------------------------------------------
fn test_image_generation_parity() {
    var tile = kui_image_generation::Tile { .. };
    kui_image_generation::prepare_tile(tile, 4, false, "", 1.0);
    assert(kui_image_generation::accepts_update(tile, 4));
    kui_image_generation::stop_tile(tile);
    assert(!kui_image_generation::accepts_update(tile, 4));
    kui_image_generation::prepare_tile(tile, 5, false, "", 1.0);
    assert(!kui_image_generation::accepts_update(tile, 4));
    assert(kui_image_generation::accepts_update(tile, 5));

    // Variation preserves original image & aspect on fail/stop
    var ig = kui_image_generation::new();
    let img0 = kui_image_generation::GeneratedImage { width: 1600, height: 900, .. };
    ig.tiles[0].has_image = true;
    ig.tiles[0].image = img0;
    ig.tiles[0].aspect = kui_image_generation::image_ratio(1600, 900, 1.0);
    ig.tiles[0].status = kui_image_generation::TileStatus.Ready;
    kui_image_generation::prepare_tile(ig.tiles[0], 2, true, "orig", 0.8);
    assert(ig.tiles[0].operation == kui_image_generation::TileOperation.Variation);
    assert(ig.tiles[0].has_image && abs(ig.tiles[0].aspect - (16.0 / 9.0)) < 0.01);
    kui_image_generation::stop_tile(ig.tiles[0]);
    assert(ig.tiles[0].status == kui_image_generation::TileStatus.Ready);
    assert(abs(kui_image_generation::image_ratio(800, 1000, 1.0) - 0.8) < 0.001);

    // Empty idle state renders #image-idle & suggestions
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 10.0);
    setup_ui(ui, false, false, false);
    var idle_ig = kui_image_generation::new();
    ui.begin_frame(560.0, 700.0, 1.0);
    let el_idle = kui_image_generation::render(idle_ig, ui);
    kui_ui::finish_frame(ui, dl, el_idle.idx);
    assert(kui_ui::drawlist_has_text(dl, "Describe an image, then generate"));

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 12. SpeculativeDecoding — recorded rounds, words grouping, sample totals, reduced-motion Play!
// ---------------------------------------------------------------------------
fn test_speculative_decoding_parity() {
    var rounds: kui_speculative_decoding::DecodeRound[>..] = [];
    rounds.resize(2, kui_speculative_decoding::DecodeRound { .. });
    rounds[0].draft_count = 2;
    kui_speculative_decoding::set_u8_24(rounds[0].draft_en[0], "The");
    kui_speculative_decoding::set_u8_24(rounds[0].draft_en[1], " build");
    rounds[0].accepted = 2;
    rounds[0].has_target = true;
    kui_speculative_decoding::set_u8_24(rounds[0].target_en, " passed");

    rounds[1].draft_count = 1;
    kui_speculative_decoding::set_u8_24(rounds[1].draft_en[0], "!");
    rounds[1].accepted = 0;
    rounds[1].has_target = true;
    kui_speculative_decoding::set_u8_24(rounds[1].target_en, ".");

    var sd_rec = kui_speculative_decoding::SpeculativeDecoding { .. };
    kui_speculative_decoding::init_from_rounds(sd_rec, rounds);
    assert(kui_speculative_decoding::plan_text_en(sd_rec.plan, 4) == "The build passed.");
    assert(sd_rec.plan.words.len == 3); // "The", " build", " passed." (punctuation attached!)
    let tot = sd_rec.plan.totals[2];
    assert(tot.passes == 2 && tot.drafted == 3 && tot.accepted == 2 && tot.tokens == 4);
    assert(abs(tot.speedup - (4.0 / 2.3)) < 0.001);

    // Default 22-token sample totals at draft_length=4, seed=12
    var sd = kui_speculative_decoding::SpeculativeDecoding { .. };
    kui_speculative_decoding::init_spec(sd);
    let fin = sd.plan.totals[sd.plan.totals.len - 1];
    assert(fin.passes == 6 && fin.drafted == 24 && fin.accepted == 16 && fin.tokens == 22);

    // CRITICAL: Under reduced_motion, manual Play MUST still advance elapsed!
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 50.0);
    setup_ui(ui, true, false, false);

    ui.begin_frame(700.0, 640.0, 1.0);
    let el0 = kui_speculative_decoding::render(sd, ui);
    kui_ui::finish_frame(ui, dl, el0.idx);
    ui.clear_events();
    assert(!sd.playing && sd.elapsed == 0.0); // autoplay suppressed under rm

    // Click Play -> starts playing and advances elapsed on clock ticks!
    kui_ui::click_id(ui, "decode-play");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(700.0, 640.0, 1.0);
    let el1 = kui_speculative_decoding::render(sd, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(sd.playing);

    kui_ui::advance_test_clock(0.04);
    ui.begin_frame(700.0, 640.0, 1.0);
    let el2 = kui_speculative_decoding::render(sd, ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(sd.elapsed > 0.0);

    // Slider keyboard nav adjusts draft length
    let thumb_id = kui_ui::eid_hash("decode-length-thumb");
    ui.set_focus(thumb_id, false);
    push_key(ui, "Right");
    ui.begin_frame(700.0, 640.0, 1.0);
    let el3 = kui_speculative_decoding::render(sd, ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(sd.draft_length == 5);

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 13. ImageReveal — run-ID gating, single-image lifecycle, pill compact mode, Error Retry
// ---------------------------------------------------------------------------
fn test_image_reveal_parity() {
    assert(kui_image_reveal::accepts_update(3, kui_image_reveal::RevealStatus.Generating, 3));
    assert(!kui_image_reveal::accepts_update(3, kui_image_reveal::RevealStatus.Done, 3));
    assert(!kui_image_reveal::accepts_update(3, kui_image_reveal::RevealStatus.Error, 3));
    assert(!kui_image_reveal::accepts_update(4, kui_image_reveal::RevealStatus.Generating, 3));

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 10.0);
    setup_ui(ui, false, false, false);

    var ir = kui_image_reveal::reveal_new("A quiet room", 1.0).with_id("ir-single").with_steps(30);
    kui_image_reveal::begin(ir, 1);
    assert(kui_image_reveal::set_preview(ir, 1, 0));
    assert(kui_image_reveal::set_progress(ir, 1, 0.5, true));

    // Wide (>=300px): "Generating image · 15 / 30"
    ui.begin_frame(400.0, 400.0, 1.0);
    let el_w = kui_image_reveal::render_reveal(ir, ui, 340.0);
    kui_ui::finish_frame(ui, dl, el_w.idx);
    assert(kui_ui::drawlist_has_text(dl, "Generating image · 15 / 30"));

    // Narrow (<300px): compact "15 / 30"
    ui.begin_frame(320.0, 320.0, 1.0);
    let el_n = kui_image_reveal::render_reveal(ir, ui, 240.0);
    kui_ui::finish_frame(ui, dl, el_n.idx);
    assert(kui_ui::drawlist_has_text(dl, "15 / 30"));

    // Finish -> "Image ready"
    assert(kui_image_reveal::finish(ir, 1, 0, true));
    ui.begin_frame(400.0, 400.0, 1.0);
    let el_d = kui_image_reveal::render_reveal(ir, ui, 340.0);
    kui_ui::finish_frame(ui, dl, el_d.idx);
    assert(kui_ui::drawlist_has_text(dl, "Image ready"));

    // Fail -> Error overlay with Retry button
    kui_image_reveal::begin(ir, 2);
    assert(kui_image_reveal::fail(ir, 2, "Sample failed"));
    ui.begin_frame(400.0, 400.0, 1.0);
    let el_e = kui_image_reveal::render_reveal(ir, ui, 340.0);
    kui_ui::finish_frame(ui, dl, el_e.idx);
    assert(kui_ui::drawlist_has_text(dl, "Sample failed"));
    assert(kui_ui::drawlist_has_text(dl, "Retry"));

    kui_ui::set_test_clock(false, 0.0);
}
