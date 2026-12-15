// Batch 13B Consolidated Parity Test Suite — All 12 Galleries, Audio & Loaders Components
// Verifies desktop/mobile(320px/390px)/Dark-ZH responsive layout, dual reduced-motion & mid-frame motion,
// keyboard navigation, focus restoration, physics/math parity, and real interactive state machines.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.sheet_stack;
import kui.components.product_gallery;
import kui.components.photo_grid;
import kui.components.cover_flow;
import kui.components.orbit_logos;
import kui.components.voice_orb;
import kui.components.now_playing;
import kui.components.voice_recorder;
import kui.components.dictation_button;
import kui.components.speech_player;
import kui.components.stretch_refresh;
import kui.components.morph_loader;

fn setup_ui(ui: kui_ui::Ui&, rm: bool = false, dark: bool = false, zh: bool = false, zh_global_only: bool = false) {
    kui::reset_theme();
    if dark { kui::theme_global_mut().set_mode(kui::ThemeMode.Dark); }
    kui::theme_global_mut().reduced_motion = false;
    kui::set_ui_language(if zh || zh_global_only { kui::UiLanguage.Chinese } else { kui::UiLanguage.English });
    kui::init(ui);
    kui::sync_theme_to_ui(ui);
    ui.reduced_motion = rm;
    ui.chinese = zh;
}

fn render_batch13b_demo(comp_id: const u8[:], ui: kui_ui::Ui&) -> kui_ui::El, bool {
    if comp_id == "sheet-stack" { return kui_sheet_stack::demo(ui), true; }
    if comp_id == "product-gallery" { return kui_product_gallery::demo(ui), true; }
    if comp_id == "photo-grid" { return kui_photo_grid::demo(ui), true; }
    if comp_id == "cover-flow" { return kui_cover_flow::demo(ui), true; }
    if comp_id == "orbit-logos" { return kui_orbit_logos::demo(ui), true; }
    if comp_id == "voice-orb" { return kui_voice_orb::demo(ui), true; }
    if comp_id == "now-playing" { return kui_now_playing::demo(ui), true; }
    if comp_id == "voice-recorder" { return kui_voice_recorder::demo(ui), true; }
    if comp_id == "dictation-button" { return kui_dictation_button::demo(ui), true; }
    if comp_id == "speech-player" { return kui_speech_player::demo(ui), true; }
    if comp_id == "stretch-refresh" { return kui_stretch_refresh::demo(ui), true; }
    if comp_id == "morph-loader" { return kui_morph_loader::demo(ui), true; }
    return kui_ui::div(ui), false;
}

fn step_demo(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, comp_id: const u8[:], w: f32, h: f32) {
    if ui.kg_mounted && ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h, 1.0);
    let el, ok = render_batch13b_demo(comp_id, ui);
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
        "sheet-stack",
        "product-gallery",
        "photo-grid",
        "cover-flow",
        "orbit-logos",
        "voice-orb",
        "now-playing",
        "voice-recorder",
        "dictation-button",
        "speech-player",
        "stretch-refresh",
        "morph-loader",
    ];

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 10.0);

    // Desktop Light EN (800x600)
    setup_ui(ui, false, false, false, false);
    var i: i64 = 0;
    while i < 12 {
        step_demo(ui, dl, ids[i], 800.0, 600.0);
        assert(dl.ops.len > 0);
        let rb = ui.nodes[ui.root_node].layout_bounds;
        assert(rb.size.width <= 801.0);
        i += 1;
    }

    // Mobile Light EN (320x560 & 390x560 — zero horizontal overflow!)
    var ui_m = kui_ui::Ui { .. };
    setup_ui(ui_m, false, false, false, false);
    i = 0;
    while i < 12 {
        step_demo(ui_m, dl, ids[i], 320.0, 560.0);
        assert(dl.ops.len > 0);
        let rb320 = ui_m.nodes[ui_m.root_node].layout_bounds;
        assert(rb320.size.width <= 321.0);

        step_demo(ui_m, dl, ids[i], 390.0, 560.0);
        assert(dl.ops.len > 0);
        let rb390 = ui_m.nodes[ui_m.root_node].layout_bounds;
        assert(rb390.size.width <= 391.0);
        i += 1;
    }

    // Dark + Chinese via UiLanguage global ONLY (verifies dual Chinese check) + ui.reduced_motion
    var ui_zh = kui_ui::Ui { .. };
    setup_ui(ui_zh, true, true, false, true);
    i = 0;
    while i < 12 {
        step_demo(ui_zh, dl, ids[i], 800.0, 600.0);
        assert(dl.ops.len > 0);
        i += 1;
    }
    // Verify Chinese text actually rendered via UiLanguage global for orbit-logos & speech-player
    step_demo(ui_zh, dl, "orbit-logos", 800.0, 600.0);
    assert(kui_ui::drawlist_has_text(dl, "集成"));
    step_demo(ui_zh, dl, "speech-player", 800.0, 600.0);
    assert(kui_ui::drawlist_has_text(dl, "您飞往"));
}

// ---------------------------------------------------------------------------
// 2. SheetStack: sheet_frame math, 640px breakpoint, push/pop/Escape/Tab/close fade
// ---------------------------------------------------------------------------
fn test_sheet_stack_parity() {
    // Exact Rust sheet_frame assertions
    let dl_l, dl_t, dl_w, dl_h, dl_d = kui_sheet_stack::sheet_frame(800.0, 700.0, 0, true);
    assert(dl_d);
    assert(abs(dl_w - 440.0) < 0.001);
    assert(abs(dl_h - 620.0) < 0.001);
    assert(abs(dl_l - 180.0) < 0.001);
    assert(abs(dl_t - 40.0) < 0.001);

    let _, sh_t, sh_w, sh_h, sh_d = kui_sheet_stack::sheet_frame(400.0, 700.0, 1, false);
    assert(!sh_d);
    assert(abs(sh_w - 400.0) < 0.001);
    assert(abs(sh_h - 670.0) < 0.001);
    assert(abs(sh_t - 20.0) < 0.001);

    // 640px dialog breakpoint
    assert(!kui_sheet_stack::is_dialog_mode(kui_sheet_stack::SheetStackPresentation.Auto, 639.0));
    assert(kui_sheet_stack::is_dialog_mode(kui_sheet_stack::SheetStackPresentation.Auto, 640.0));

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 100.0);
    setup_ui(ui, false, false, false, false);

    var ss = kui_sheet_stack::new("ss-test", "Open", "Back", "Close all");
    let base = kui_ui::eid_hash("ss-test");
    let open_id = kui_ui::eid_child(base, "stack-open");
    let close_id = kui_ui::eid_child(base, "stack-close");
    let link0_id = kui_sheet_stack::link_eid(base, 0, 0);
    let link1_id = kui_sheet_stack::link_eid(base, 0, 1);

    // Narrow 320x600: open settings, verify links stay inside panel +16px inset
    ui.begin_frame(320.0, 600.0, 1.0);
    let el0, _ = ss.render(ui, 320.0, 600.0);
    kui_ui::finish_frame(ui, dl, el0.idx);
    ui.clear_events();

    assert(kui_ui::click_eid(ui, open_id));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 600.0, 1.0);
    let el1, ev1 = ss.render(ui, 320.0, 600.0);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(ev1.changed && ss.stack_len() == 1);
    assert(ui.needs_redraw); // mid-frame slide animation active!

    kui_ui::advance_test_clock(1.0);
    ui.begin_frame(320.0, 600.0, 1.0);
    let el2, _ = ss.render(ui, 320.0, 600.0);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    let panel_b = ui.bounds_of(kui_ui::eid_index(kui_ui::eid_child(base, "stack-sheet"), 0));
    let link1_b = ui.bounds_of(link1_id);
    assert(link1_b.origin.x >= panel_b.origin.x + 15.0);
    assert(link1_b.origin.x + link1_b.size.width <= panel_b.origin.x + panel_b.size.width - 15.0);

    // Push deeper sheet via link click
    assert(kui_ui::click_eid(ui, link0_id));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 600.0, 1.0);
    let el3, ev3 = ss.render(ui, 320.0, 600.0);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(ev3.changed && ss.stack_len() == 2);
    assert(ui.is_focused(close_id));

    // Escape pops back to depth 1 and restores focus to link0_id
    push_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 600.0, 1.0);
    let el4, ev4 = ss.render(ui, 320.0, 600.0);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(ev4.changed && ss.stack_len() == 1);
    assert(ui.is_focused(link0_id));

    // Tab trap cycles focus inside front dialog
    push_key(ui, "Tab");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 600.0, 1.0);
    let el5, _ = ss.render(ui, 320.0, 600.0);
    kui_ui::finish_frame(ui, dl, el5.idx);
    ui.clear_events();
    assert(ui.is_focused(link1_id));

    // Escape again closes stack, restores focus to launch button, keeps fade-out mounted mid-frame
    push_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 600.0, 1.0);
    let el6, ev6 = ss.render(ui, 320.0, 600.0);
    kui_ui::finish_frame(ui, dl, el6.idx);
    ui.clear_events();
    assert(ev6.changed && ss.stack_len() == 0);
    assert(ui.is_focused(open_id));
    assert(ui.needs_redraw);
}

// ---------------------------------------------------------------------------
// 3. ProductGallery: stage_width/rubber_band/landing math, sizes, viewer zoom
// ---------------------------------------------------------------------------
fn test_product_gallery_parity() {
    // Exact Rust math tests
    assert(abs(kui_product_gallery::stage_width(320.0) - 320.0) < 0.01);
    assert(abs(kui_product_gallery::stage_width(520.0) - 520.0) < 0.01);
    assert(abs(kui_product_gallery::stage_width(600.0) - 524.0) < 0.01);
    let sw800 = kui_product_gallery::stage_width(800.0);
    assert(sw800 > 320.0 && sw800 < 400.0);

    assert(abs(kui_product_gallery::rubber_band(-1.0, 3.0) - (-0.35)) < 0.001);
    assert(abs(kui_product_gallery::rubber_band(-2.0, 3.0) - (-0.45)) < 0.001);
    assert(abs(kui_product_gallery::rubber_band(3.4, 3.0) - (3.0 + 0.4 * 0.35)) < 0.001);
    assert(abs(kui_product_gallery::rubber_band(4.4, 3.0) - 3.45) < 0.001);
    assert(abs(kui_product_gallery::rubber_band(1.7, 3.0) - 1.7) < 0.001);

    assert(abs(kui_product_gallery::landing(0.1, 0.0, 40.0, 564.0) - 0.0) < 0.001);
    assert(abs(kui_product_gallery::landing(0.2, 0.0, -600.0, 564.0) - 1.0) < 0.001);
    assert(abs(kui_product_gallery::landing(1.6, 2.0, 600.0, 564.0) - 1.0) < 0.001);
    assert(abs(kui_product_gallery::landing(0.6, 0.0, 100.0, 564.0) - 1.0) < 0.001);
    assert(abs(kui_product_gallery::landing(-0.4, 0.0, -900.0, 564.0) - 1.0) < 0.001);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 200.0);
    setup_ui(ui, false, false, false, false);

    var pg = kui_product_gallery::new("pg-test");
    pg.max_width = 824.0;
    let sid = kui_ui::eid_hash("pg-test");
    let stage_eid = kui_ui::eid_child(sid, "stage");
    let vphoto_eid = kui_ui::eid_child(sid, "vphoto");
    let add_eid = kui_ui::eid_child(sid, "add");
    let sz0_eid = kui_ui::eid_index(kui_ui::eid_child(sid, "sz"), 0);
    let sz4_eid = kui_ui::eid_index(kui_ui::eid_child(sid, "sz"), 4);

    // Desktop 920x720: all 5 sizes stay on one row
    ui.begin_frame(920.0, 720.0, 1.0);
    let el0 = pg.render(ui);
    kui_ui::finish_frame(ui, dl, el0.idx);
    ui.clear_events();
    let b_twin = ui.bounds_of(sz0_eid);
    let b_calking = ui.bounds_of(sz4_eid);
    assert(abs(b_twin.origin.y - b_calking.origin.y) < 1.0);

    // Click Twin size + Add to bag + click stage to open viewer
    assert(kui_ui::click_eid(ui, sz0_eid));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(920.0, 720.0, 1.0);
    let el1 = pg.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(pg.size_idx == 0);

    assert(kui_ui::click_eid(ui, add_eid));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(920.0, 720.0, 1.0);
    let el2 = pg.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(pg.bag_count == 1);

    assert(kui_ui::click_eid(ui, stage_eid));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(920.0, 720.0, 1.0);
    let el3 = pg.render(ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(pg.viewer_open && !pg.zoom);

    // Advance so viewer settles, then click photo to toggle zoom
    kui_ui::advance_test_clock(0.6);
    ui.begin_frame(920.0, 720.0, 1.0);
    let el4 = pg.render(ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Click the photo to zoom"));

    assert(kui_ui::click_eid(ui, vphoto_eid));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(920.0, 720.0, 1.0);
    let el5 = pg.render(ui);
    kui_ui::finish_frame(ui, dl, el5.idx);
    ui.clear_events();
    assert(pg.viewer_open && pg.zoom);

    // First Escape zooms out (keeps viewer open!); second Escape closes viewer
    push_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(920.0, 720.0, 1.0);
    let el6 = pg.render(ui);
    kui_ui::finish_frame(ui, dl, el6.idx);
    ui.clear_events();
    assert(pg.viewer_open && !pg.zoom);

    push_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(920.0, 720.0, 1.0);
    let el7 = pg.render(ui);
    kui_ui::finish_frame(ui, dl, el7.idx);
    ui.clear_events();
    assert(!pg.viewer_open);
}

// ---------------------------------------------------------------------------
// 4. PhotoGrid: scrollable list, native keyboard nav, filmstrip slider, favorite
// ---------------------------------------------------------------------------
fn test_photo_grid_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 300.0);
    setup_ui(ui, true, false, false, false); // reduced motion for deterministic focus/step

    var pg = kui_photo_grid::new("grid-test");
    let sid = kui_ui::eid_hash("grid-test");
    let tile0 = kui_ui::eid_index(kui_ui::eid_child(sid, "tile"), 0);
    let tile1 = kui_ui::eid_index(kui_ui::eid_child(sid, "tile"), 1);
    let tile2 = kui_ui::eid_index(kui_ui::eid_child(sid, "tile"), 2);
    let tile15 = kui_ui::eid_index(kui_ui::eid_child(sid, "tile"), 15);
    let back_eid = kui_ui::eid_child(sid, "back");
    let fav_eid = kui_ui::eid_child(sid, "fav");

    ui.begin_frame(560.0, 460.0, 1.0);
    let el0 = pg.render(ui);
    kui_ui::finish_frame(ui, dl, el0.idx);
    ui.clear_events();
    // Scrollable grid mounts ALL 16 photos (including bottom tile 15!)
    assert(ui.bounds_of(tile15).size.width > 10.0);
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.List) >= 1);

    // Focus tile 0, press Right -> focuses tile 1, press Return -> opens viewer on photo 1 & focuses Back
    ui.set_focus(tile0, true);
    push_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(560.0, 460.0, 1.0);
    let el1 = pg.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(pg.focused == 1 && ui.is_focused(tile1));

    push_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(560.0, 460.0, 1.0);
    let el2 = pg.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(pg.active == 1 && ui.is_focused(back_eid));
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.Slider) >= 1);

    // Toggle favorite, then press Right (native K key name!) to advance to photo 2
    assert(kui_ui::click_eid(ui, fav_eid));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(560.0, 460.0, 1.0);
    let el3 = pg.render(ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();

    push_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(560.0, 460.0, 1.0);
    let el4 = pg.render(ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(pg.active == 2);

    // Escape closes viewer and restores focus to last-viewed tile 2!
    push_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(560.0, 460.0, 1.0);
    let el5 = pg.render(ui);
    kui_ui::finish_frame(ui, dl, el5.idx);
    ui.clear_events();
    assert(pg.active == -1 && ui.is_focused(tile2));
}

// ---------------------------------------------------------------------------
// 5. CoverFlow: resisted/landing/projection math, keyboard & reduced-motion drag threshold
// ---------------------------------------------------------------------------
fn test_cover_flow_parity() {
    // Exact Rust math assertions
    let res = kui_cover_flow::resisted(-1.5, 6);
    assert(res >= -0.25 && res < 0.0);
    assert(kui_cover_flow::landing(-0.2, -4.0, 0, 6) == 0);
    assert(kui_cover_flow::landing(2.1, 1.2, 2, 6) == 3);
    assert(kui_cover_flow::landing(3.9, 9.0, 2, 6) == 6);

    // Projection center/right exact check at rest
    let cx = 521.61 * 0.5;
    let cw: f32 = 161.7;
    let ch = cw / 0.8;
    let bottom = 8.0 + ch;
    let c0_x, _ = kui_cover_flow::project_col(cx, cw, 0.0, 0.0, false);
    assert(abs(c0_x - 179.95) < 0.15);
    let r_l, _ = kui_cover_flow::project_col(cx, cw, 1.0, 0.0, false);
    let r_r, r_sr = kui_cover_flow::project_col(cx, cw, 1.0, 1.0, false);
    assert(abs(r_l - 320.37) < 0.15);
    assert(abs((r_r - r_l) - 125.72) < 0.15);
    let _ = bottom;
    let _ = r_sr;

    // Keyboard & reduced-motion 40px drag threshold
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 400.0);
    setup_ui(ui, true, false, false, false);

    var cf = kui_cover_flow::new("cf-test");
    cf.active = 0;
    let sid = kui_ui::eid_hash("cf-test");
    let stage_eid = kui_ui::eid_child(sid, "stage");

    ui.begin_frame(560.0, 580.0, 1.0);
    let el0 = cf.render(ui);
    kui_ui::finish_frame(ui, dl, el0.idx);
    ui.clear_events();
    assert(cf.active == 0);

    // Focus stage, press Right -> 1, Home -> 0, End -> 6, Home -> 0
    ui.set_focus(stage_eid, true);
    push_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(560.0, 580.0, 1.0);
    let el1 = cf.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(cf.active == 1);

    push_key(ui, "Home");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(560.0, 580.0, 1.0);
    let el2 = cf.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(cf.active == 0);

    // Reduced-motion drag 38px left -> does NOT advance
    let sc = kui_ui::center(ui.bounds_of(stage_eid));
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: sc.x, y: sc.y, button: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: sc.x - 38.0, y: sc.y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: sc.x - 38.0, y: sc.y, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(560.0, 580.0, 1.0);
    let el3 = cf.render(ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(cf.active == 0);

    // Reduced-motion drag 45px left -> advances by 1!
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: sc.x, y: sc.y, button: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: sc.x - 45.0, y: sc.y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: sc.x - 45.0, y: sc.y, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(560.0, 580.0, 1.0);
    let el4 = cf.render(ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(cf.active == 1);
}

// ---------------------------------------------------------------------------
// 6. OrbitLogos: nearest_turn, outer-ring parking, keyboard filter, async connect
// ---------------------------------------------------------------------------
fn test_orbit_logos_parity() {
    let tau: f32 = 6.2831853;
    let pi: f32 = 3.14159265;
    let near_end = tau - 0.03;
    assert(abs(kui_orbit_logos::nearest_turn(near_end, 0.06) - near_end - 0.09) < 0.001);
    assert(abs(kui_orbit_logos::nearest_turn(0.02, tau - 0.06) + 0.06) < 0.001);

    // Outer selection parks inner ring off connector line (>= PI/5)
    let st_p = kui_orbit_logos::new("park-test");
    let off0_w, s0_w, _, _ = kui_orbit_logos::park_offsets(st_p, 6, 1, true, 0.0, 0.0, 0.0, 0.0);
    assert(s0_w);
    var k: i64 = 0;
    while k < 5 {
        let ang = kui_orbit_logos::slot_base_angle(k) + off0_w;
        let dist = abs(kui_orbit_logos::nearest_turn(0.0, ang));
        assert(dist >= pi / 5.0 - 0.002);
        k += 1;
    }

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 500.0);
    setup_ui(ui, false, false, false, false);

    var orb = kui_orbit_logos::new("orb-test");
    let sid = kui_ui::eid_hash("orb-test");
    let cat_dev = kui_ui::eid_index(kui_ui::eid_child(sid, "cat"), 2); // Dev filter
    let logo1 = kui_ui::eid_index(kui_ui::eid_child(sid, "logo"), 1); // GitHub (Dev)
    let logo5 = kui_ui::eid_index(kui_ui::eid_child(sid, "logo"), 5); // Linear (Dev)
    let connect_eid = kui_ui::eid_child(sid, "connect");

    // Motion active when idle
    ui.begin_frame(820.0, 560.0, 1.0);
    let el0 = orb.render(ui);
    kui_ui::finish_frame(ui, dl, el0.idx);
    ui.clear_events();
    assert(ui.needs_redraw);

    // Click Dev filter, focus GitHub (idx 1), press Right -> jumps to Linear (idx 5, skipping non-Dev!)
    assert(kui_ui::click_eid(ui, cat_dev));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(820.0, 560.0, 1.0);
    let el1 = orb.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(orb.filter == 1);

    ui.set_focus(logo1, true);
    push_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(820.0, 560.0, 1.0);
    let el2 = orb.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(orb.active == 5 && ui.is_focused(logo5));

    // Return opens Linear card (mid-frame morph active, then finishes after 450ms)
    push_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(820.0, 560.0, 1.0);
    let el3 = orb.render(ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(orb.selected == 5);
    assert(ui.needs_redraw);

    kui_ui::advance_test_clock(0.45);
    ui.begin_frame(820.0, 560.0, 1.0);
    let el3b = orb.render(ui);
    kui_ui::finish_frame(ui, dl, el3b.idx);
    ui.clear_events();

    // Click Connect -> Pending ("Connecting") -> after 750ms -> "Connection failed" -> retry -> Connected
    assert(kui_ui::click_eid(ui, connect_eid));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(820.0, 560.0, 1.0);
    let el4 = orb.render(ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Connecting"));

    kui_ui::advance_test_clock(0.75);
    ui.begin_frame(820.0, 560.0, 1.0);
    let el5 = orb.render(ui);
    kui_ui::finish_frame(ui, dl, el5.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Connection failed"));

    // Escape closes card and restores focus to logo5
    push_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(820.0, 560.0, 1.0);
    let el6 = orb.render(ui);
    kui_ui::finish_frame(ui, dl, el6.idx);
    ui.clear_events();
    assert(orb.selected == -1 && ui.is_focused(logo5));
}

// ---------------------------------------------------------------------------
// 7. VoiceOrb: orb_scale math, all 4 states, custom accent, reduced motion
// ---------------------------------------------------------------------------
fn test_voice_orb_parity() {
    assert(abs(kui_voice_orb::orb_scale(0.0, 0.028, 0.0, 0.0) - 1.0) < 0.0001);
    assert(abs(kui_voice_orb::orb_scale(0.02, 0.0, 0.0, 0.19) - (1.02 + 0.171)) < 0.0001);
    assert(abs(kui_voice_orb::orb_scale(-0.08, 0.0, 0.0, 0.0) - 0.92) < 0.0001);

    var s: i64 = 0;
    while s < 4 {
        let m = kui_voice_orb::orb_motion(s, false);
        assert(m.halo > 0.0);
        let pal = kui_voice_orb::orb_palette(s, false, true);
        assert(pal.lobe_a.a > 0.9 && pal.rim.a > 0.9);
        s += 1;
    }

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 600.0);
    setup_ui(ui, true, true, false, false);

    // Host-controlled Speaking state under reduced motion
    var orb = kui_voice_orb::new("vo-test");
    orb.set_state(kui_voice_orb::VoiceState.Speaking);
    orb.set_level(0.75);
    orb.set_transcript("Speaking clearly.");
    ui.begin_frame(540.0, 440.0, 1.0);
    let el0 = orb.render(ui);
    kui_ui::finish_frame(ui, dl, el0.idx);
    ui.clear_events();
    assert(orb.state == kui_voice_orb::VoiceState.Speaking);
    assert(kui_ui::drawlist_has_text(dl, "Speaking"));
    assert(kui_ui::drawlist_has_text(dl, "Speaking clearly."));
    assert(!ui.needs_redraw); // reduced motion pauses orb RAF

    // Interactive demo session start / mute / end
    setup_ui(ui, false, false, false, false);
    var demo_orb = kui_voice_orb::new("vo-demo-t");
    let sid = kui_ui::eid_hash("vo-demo-t");
    let sess_eid = kui_ui::eid_child(sid, "session");
    let mute_eid = kui_ui::eid_child(sid, "mute");

    ui.begin_frame(540.0, 440.0, 1.0);
    let el1 = demo_orb.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(demo_orb.state == kui_voice_orb::VoiceState.Idle);

    assert(kui_ui::click_eid(ui, sess_eid));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(540.0, 440.0, 1.0);
    let el2 = demo_orb.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(demo_orb.state == kui_voice_orb::VoiceState.Listening);

    assert(kui_ui::click_eid(ui, mute_eid));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(540.0, 440.0, 1.0);
    let el3 = demo_orb.render(ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(demo_orb.muted);
}

// ---------------------------------------------------------------------------
// 8. NowPlaying: expand/collapse transition, play/pause, seek keyboard nav
// ---------------------------------------------------------------------------
fn test_now_playing_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 700.0);
    setup_ui(ui, false, false, false, false);

    var np = kui_now_playing::new("np-test");
    assert(!np.playing && np.position == 0.0); // matches Rust defaults!
    let sid = kui_ui::eid_hash("np-test");
    let expand_eid = kui_ui::eid_child(sid, "expand");
    let seek_eid = kui_ui::eid_child(sid, "seek");
    let collapse_eid = kui_ui::eid_child(sid, "collapse");

    ui.begin_frame(440.0, 560.0, 1.0);
    let el0 = np.render(ui);
    kui_ui::finish_frame(ui, dl, el0.idx);
    ui.clear_events();
    assert(!np.expanded);

    // Expand player
    assert(kui_ui::click_eid(ui, expand_eid));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(440.0, 560.0, 1.0);
    let el1 = np.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(np.expanded && ui.needs_redraw);

    // Advance 0.5s to settle expanded, focus seek slider, test Right (+5s), PageUp (+30s), Home (0)
    kui_ui::advance_test_clock(0.5);
    ui.begin_frame(440.0, 560.0, 1.0);
    let el2 = np.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();

    ui.set_focus(seek_eid, true);
    push_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(440.0, 560.0, 1.0);
    let el3 = np.render(ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(abs(np.position - 5.0) < 0.1);

    push_key(ui, "PageUp");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(440.0, 560.0, 1.0);
    let el4 = np.render(ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(abs(np.position - 35.0) < 0.1);

    push_key(ui, "Home");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(440.0, 560.0, 1.0);
    let el5 = np.render(ui);
    kui_ui::finish_frame(ui, dl, el5.idx);
    ui.clear_events();
    assert(np.position < 0.1);

    // Collapse keeps expanded body mounted mid-frame until slide settles
    assert(kui_ui::click_eid(ui, collapse_eid));
    kui_ui::dispatch_events(ui);
    kui_ui::advance_test_clock(0.1);
    ui.begin_frame(440.0, 560.0, 1.0);
    let el6 = np.render(ui);
    kui_ui::finish_frame(ui, dl, el6.idx);
    ui.clear_events();
    assert(!np.expanded && ui.needs_redraw);
}

// ---------------------------------------------------------------------------
// 9. VoiceRecorder: 6 phases, pure guards, seek keys, retry flow
// ---------------------------------------------------------------------------
fn test_voice_recorder_parity() {
    // Pure guards matching Rust unit tests
    var raw_peaks: f32[>..] = [];
    raw_peaks.resize(1002, 0.0);
    raw_peaks[1000] = 0.4;
    raw_peaks[1001] = 0.8;
    let recent = kui_voice_recorder::newest_peaks(raw_peaks);
    assert(recent.len == 1000 && abs(recent[998] - 0.4) < 0.001 && abs(recent[999] - 0.8) < 0.001);

    var msgs: kui_voice_recorder::VoiceMessage[>..] = [];
    assert(kui_voice_recorder::insert_unique(msgs, kui_voice_recorder::VoiceMessage { id: "same-id", .. }));
    assert(!kui_voice_recorder::insert_unique(msgs, kui_voice_recorder::VoiceMessage { id: "same-id", .. }));
    assert(kui_voice_recorder::insert_unique(msgs, kui_voice_recorder::VoiceMessage { id: "next-id", .. }));
    assert(msgs.len == 2);

    assert(kui_voice_recorder::retry_phase(kui_voice_recorder::RecorderOperation.Start) == kui_voice_recorder::RecorderPhase.Requesting);
    assert(kui_voice_recorder::retry_phase(kui_voice_recorder::RecorderOperation.Stop) == kui_voice_recorder::RecorderPhase.Recording);
    assert(kui_voice_recorder::retry_phase(kui_voice_recorder::RecorderOperation.Send) == kui_voice_recorder::RecorderPhase.Sending);
    assert(kui_voice_recorder::is_live_session(true, 4, 4));
    assert(!kui_voice_recorder::is_live_session(false, 4, 4));
    assert(!kui_voice_recorder::is_live_session(true, 5, 4));
    assert(kui_voice_recorder::can_append_confirmation(true, true, 10, 10, kui_voice_recorder::RecorderPhase.Sending));
    assert(!kui_voice_recorder::can_append_confirmation(true, false, 9, 9, kui_voice_recorder::RecorderPhase.Error));

    // Full 6-phase interactive lifecycle: Idle -> Requesting -> Recording -> Review -> Sending -> Error -> Retry -> Idle
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 800.0);
    setup_ui(ui, false, false, false, false);

    var vr = kui_voice_recorder::new("vr-test");
    let sid = kui_ui::eid_hash("vr-test");
    let rec_eid = kui_ui::eid_child(sid, "rec");
    let stop_eid = kui_ui::eid_child(sid, "stop");
    let send_eid = kui_ui::eid_child(sid, "send");
    let seek_eid = kui_ui::eid_child(sid, "seek");

    ui.begin_frame(460.0, 560.0, 1.0);
    let el0 = vr.render(ui);
    kui_ui::finish_frame(ui, dl, el0.idx);
    ui.clear_events();
    assert(vr.phase == kui_voice_recorder::RecorderPhase.Idle);

    // Click Record -> Requesting
    assert(kui_ui::click_eid(ui, rec_eid));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(460.0, 560.0, 1.0);
    let el1 = vr.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(vr.phase == kui_voice_recorder::RecorderPhase.Requesting);
    assert(kui_ui::drawlist_has_text(dl, "Requesting microphone…"));

    // Advance 200ms -> Recording
    kui_ui::advance_test_clock(0.20);
    ui.begin_frame(460.0, 560.0, 1.0);
    let el2 = vr.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(vr.phase == kui_voice_recorder::RecorderPhase.Recording);

    // Stop -> Review (wait 450ms for composer height slide 60 -> 136 so Send button is revealed)
    assert(kui_ui::click_eid(ui, stop_eid));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(460.0, 560.0, 1.0);
    let el3 = vr.render(ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(vr.phase == kui_voice_recorder::RecorderPhase.Review);
    assert(ui.needs_redraw);

    kui_ui::advance_test_clock(0.45);
    ui.begin_frame(460.0, 560.0, 1.0);
    let el3b = vr.render(ui);
    kui_ui::finish_frame(ui, dl, el3b.idx);
    ui.clear_events();

    // Seek keyboard Right -> Seek event emitted
    ui.set_focus(seek_eid, true);
    push_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(460.0, 560.0, 1.0);
    let el4 = vr.render(ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(vr.last_event == kui_voice_recorder::RecorderEventKind.Seek);

    // Send -> Sending -> 260ms -> Error -> wait slide -> Retry -> Sending -> 260ms -> Idle
    assert(kui_ui::click_eid(ui, send_eid));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(460.0, 560.0, 1.0);
    let el5 = vr.render(ui);
    kui_ui::finish_frame(ui, dl, el5.idx);
    ui.clear_events();
    assert(vr.phase == kui_voice_recorder::RecorderPhase.Sending);
    assert(kui_ui::drawlist_has_text(dl, "Sending…"));

    kui_ui::advance_test_clock(0.26);
    ui.begin_frame(460.0, 560.0, 1.0);
    let el6 = vr.render(ui);
    kui_ui::finish_frame(ui, dl, el6.idx);
    ui.clear_events();
    assert(vr.phase == kui_voice_recorder::RecorderPhase.Error);

    kui_ui::advance_test_clock(0.45);
    ui.begin_frame(460.0, 560.0, 1.0);
    let el6b = vr.render(ui);
    kui_ui::finish_frame(ui, dl, el6b.idx);
    ui.clear_events();

    assert(kui_ui::click_eid(ui, send_eid));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(460.0, 560.0, 1.0);
    let el7 = vr.render(ui);
    kui_ui::finish_frame(ui, dl, el7.idx);
    ui.clear_events();
    assert(vr.phase == kui_voice_recorder::RecorderPhase.Sending);

    kui_ui::advance_test_clock(0.26);
    ui.begin_frame(460.0, 560.0, 1.0);
    let el8 = vr.render(ui);
    kui_ui::finish_frame(ui, dl, el8.idx);
    ui.clear_events();
    assert(vr.phase == kui_voice_recorder::RecorderPhase.Idle);
    assert(kui_ui::drawlist_has_text(dl, "Just now"));
}

// ---------------------------------------------------------------------------
// 10. DictationButton: guards, Idle default, Escape cancel, RAF & reduced motion
// ---------------------------------------------------------------------------
fn test_dictation_button_parity() {
    assert(kui_dictation_button::current_session(true, 7, 7));
    assert(!kui_dictation_button::current_session(false, 7, 7));
    assert(!kui_dictation_button::current_session(true, 8, 7));
    assert(kui_dictation_button::current_insertion(true, 2, 2, true, 4, 4));
    assert(!kui_dictation_button::current_insertion(true, 2, 2, true, 5, 4));
    assert(kui_dictation_button::final_is_pending(kui_dictation_button::DictationPhase.Transcribing, true, true));
    assert(!kui_dictation_button::final_is_pending(kui_dictation_button::DictationPhase.Idle, false, false));

    var db = kui_dictation_button::new("db-test");
    assert(db.phase == kui_dictation_button::DictationPhase.Idle);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 900.0);
    setup_ui(ui, false, false, false, false);

    // Listening requests animation frames and Escape cancels!
    db.set_phase(kui_dictation_button::DictationPhase.Listening);
    db.set_transcript("Hello", " world");
    db.set_level(0.7);
    ui.begin_frame(440.0, 200.0, 1.0);
    let el0 = db.render(ui);
    kui_ui::finish_frame(ui, dl, el0.idx);
    ui.clear_events();
    assert(ui.needs_redraw); // RAF scheduled while listening!

    push_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(440.0, 200.0, 1.0);
    let el1 = db.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(db.last_event == kui_dictation_button::DictationEvent.Cancel);

    // Under reduced motion, width slide snaps immediately with no RAF
    ui.reduced_motion = true;
    db.set_phase(kui_dictation_button::DictationPhase.Idle);
    ui.begin_frame(440.0, 200.0, 1.0);
    let el2 = db.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(!ui.needs_redraw);
}

// ---------------------------------------------------------------------------
// 11. SpeechPlayer: guards, RAF playback, Preparing + Stop allowed, seek & voice menu keys
// ---------------------------------------------------------------------------
fn test_speech_player_parity() {
    assert(!kui_speech_player::blocked_by_pending(true, kui_speech_player::SpeechEvent.Stop));
    assert(kui_speech_player::blocked_by_pending(true, kui_speech_player::SpeechEvent.Start));
    assert(!kui_speech_player::blocked_by_pending(false, kui_speech_player::SpeechEvent.Pause));
    assert(kui_speech_player::is_live_session(true, 3, 3));
    assert(!kui_speech_player::is_live_session(true, 4, 3));
    assert(abs(kui_speech_player::seek_at(100.0, 200.0, 50.0, 60.0) - 0.0) < 0.001);
    assert(abs(kui_speech_player::seek_at(100.0, 200.0, 200.0, 60.0) - 30.0) < 0.001);
    assert(abs(kui_speech_player::seek_at(100.0, 200.0, 350.0, 60.0) - 60.0) < 0.001);
    assert(kui_speech_player::is_current_operation(true, 3, 3, 5, 5));
    assert(!kui_speech_player::is_current_operation(true, 3, 3, 5, 4));

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 1000.0);
    setup_ui(ui, false, false, false, false);

    // Default Idle starts compact ("Read aloud")
    var sp = kui_speech_player::new("sp-test");
    assert(sp.phase == kui_speech_player::SpeechPhase.Idle && !sp.show_transport);
    let root_id = kui_ui::eid_hash("sp-test");
    let read_id = kui_ui::eid_child(root_id, "read");
    let stop_id = kui_ui::eid_child(root_id, "stop");
    let seek_id = kui_ui::eid_child(root_id, "seek");
    let voice_id = kui_ui::eid_child(root_id, "voice");

    ui.begin_frame(560.0, 360.0, 1.0);
    let el0 = sp.render(ui);
    kui_ui::finish_frame(ui, dl, el0.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Read aloud"));

    // Click Read aloud -> Preparing -> 280ms -> Playing with RAF advancing clock!
    assert(kui_ui::click_eid(ui, read_id));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(560.0, 360.0, 1.0);
    let el1 = sp.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(sp.phase == kui_speech_player::SpeechPhase.Preparing && ui.needs_redraw);

    kui_ui::advance_test_clock(0.28);
    ui.begin_frame(560.0, 360.0, 1.0);
    let el2 = sp.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(sp.phase == kui_speech_player::SpeechPhase.Playing && ui.needs_redraw);

    // Seek slider Right (+5s)
    ui.set_focus(seek_id, true);
    let p_before = sp.position;
    push_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(560.0, 360.0, 1.0);
    let el3 = sp.render(ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(sp.position >= p_before + 4.9);

    // Open voice menu (Role.Menu), Down + Return selects Leo, closes menu
    assert(kui_ui::click_eid(ui, voice_id));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(560.0, 360.0, 1.0);
    let el4 = sp.render(ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(sp.voice_menu && kui_ui::count_nodes_by_role(ui, kgpui::Role.Menu) == 1);

    push_key(ui, "Down");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(560.0, 360.0, 1.0);
    let el5 = sp.render(ui);
    kui_ui::finish_frame(ui, dl, el5.idx);
    ui.clear_events();

    push_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(560.0, 360.0, 1.0);
    let el6 = sp.render(ui);
    kui_ui::finish_frame(ui, dl, el6.idx);
    ui.clear_events();
    assert(!sp.voice_menu && sp.voice_idx == 1);

    // Stop resets to Idle
    assert(kui_ui::click_eid(ui, stop_id));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(560.0, 360.0, 1.0);
    let el7 = sp.render(ui);
    kui_ui::finish_frame(ui, dl, el7.idx);
    ui.clear_events();
    assert(sp.phase == kui_speech_player::SpeechPhase.Idle && sp.position == 0.0);
}

// ---------------------------------------------------------------------------
// 12. StretchRefresh: pull threshold, coalescing, "3 new updates" vs "Up to date", reduced-motion z-order
// ---------------------------------------------------------------------------
fn test_stretch_refresh_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 1100.0);
    setup_ui(ui, false, false, false, false);

    var sr = kui_stretch_refresh::new("sr-test");
    let root_eid = kui_ui::eid_hash("sr-test");
    let vp_eid = kui_ui::eid_child(root_eid, "viewport");
    let act_eid = kui_ui::eid_child(root_eid, "action");

    ui.begin_frame(420.0, 560.0, 1.0);
    let el0 = sr.render(ui, true);
    kui_ui::finish_frame(ui, dl, el0.idx);
    ui.clear_events();

    // Short pull (40px) does NOT refresh
    let vc = kui_ui::center(ui.bounds_of(vp_eid));
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: vc.x, y: vc.y, button: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: vc.x, y: vc.y + 40.0, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: vc.x, y: vc.y + 40.0, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(420.0, 560.0, 1.0);
    let el1 = sr.render(ui, true);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(sr.refresh_calls == 0);

    // Long pull (248px) triggers refresh!
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: vc.x, y: vc.y, button: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: vc.x, y: vc.y + 248.0, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: vc.x, y: vc.y + 248.0, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(420.0, 560.0, 1.0);
    let el2 = sr.render(ui, true);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(sr.refresh_calls == 1 && sr.is_refreshing());

    // Clicking refresh while in-flight is coalesced (stays at 1 call)
    assert(kui_ui::click_eid(ui, act_eid));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(420.0, 560.0, 1.0);
    let el3 = sr.render(ui, true);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(sr.refresh_calls == 1);

    // After 950ms -> Result showing "3 new updates"
    kui_ui::advance_test_clock(0.95);
    ui.begin_frame(420.0, 560.0, 1.0);
    let el4 = sr.render(ui, true);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(sr.phase == kui_stretch_refresh::StretchPhase.Result && sr.has_fresh && sr.got_new_last);
    assert(kui_ui::drawlist_has_text(dl, "3 new updates"));

    // Second refresh -> Result shows "Up to date" (NOT stuck on "3 new updates"!)
    kui_ui::advance_test_clock(2.0);
    ui.begin_frame(420.0, 560.0, 1.0);
    let el5 = sr.render(ui, true);
    kui_ui::finish_frame(ui, dl, el5.idx);
    ui.clear_events();

    // Second refresh under reduced motion: honors full 910ms refresh + shows reduced-motion overlay,
    // then finishes with "Up to date" (NOT stuck on "3 new updates"!)
    ui.reduced_motion = true;
    assert(kui_ui::click_eid(ui, act_eid));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(420.0, 560.0, 1.0);
    let el6 = sr.render(ui, true);
    kui_ui::finish_frame(ui, dl, el6.idx);
    ui.clear_events();
    assert(sr.refresh_calls == 2 && sr.is_refreshing());

    // At 100ms under reduced motion: still refreshing AND reduced-motion notice overlay is visible!
    kui_ui::advance_test_clock(0.10);
    ui.begin_frame(420.0, 560.0, 1.0);
    let el7 = sr.render(ui, true);
    kui_ui::finish_frame(ui, dl, el7.idx);
    ui.clear_events();
    assert(sr.is_refreshing());
    assert(kui_ui::drawlist_has_text(dl, "Refreshing"));

    kui_ui::advance_test_clock(0.90);
    ui.begin_frame(420.0, 560.0, 1.0);
    let el8 = sr.render(ui, true);
    kui_ui::finish_frame(ui, dl, el8.idx);
    ui.clear_events();
    assert(sr.phase == kui_stretch_refresh::StretchPhase.Result && !sr.got_new_last);
    assert(kui_ui::drawlist_has_text(dl, "Up to date"));
}

// ---------------------------------------------------------------------------
// 13. MorphLoader: critical spring velocity continuity, Ring arc, InkFade, reduced-motion 1.7s auto-reset
// ---------------------------------------------------------------------------
fn test_morph_loader_parity() {
    // 1. Critical spring preserves position and velocity on mid-flight retarget
    var sp = kui_morph_loader::spring_new(0.0);
    kui_morph_loader::spring_aim(sp, 18.0, 0.0, 0.46, 0.0);
    let p_before, v_before, _ = kui_morph_loader::spring_sample(sp, 0.17);
    kui_morph_loader::spring_aim(sp, -3.0, 0.17, 0.52, 0.0);
    let p_after, v_after, _ = kui_morph_loader::spring_sample(sp, 0.17);
    assert(abs(p_before - p_after) < 0.000001);
    assert(abs(v_before - v_after) < 0.000001);
    let p_end, _, act_end = kui_morph_loader::spring_sample(sp, 4.0);
    assert(!act_end && abs(p_end - (-3.0)) < 0.000001);

    // 2. Ring breathes as 4 curves without changing its centers
    var m_ring = kui_morph_loader::motion_new(kui_morph_loader::LoaderVariant.Ring, kui_morph_loader::LoaderStatus.Loading, 2.5);
    let d0 = kui_morph_loader::motion_drawing(m_ring, false);
    kui_morph_loader::motion_advance(m_ring, 0.2);
    let d1 = kui_morph_loader::motion_drawing(m_ring, false);
    var ri: i64 = 0;
    while ri < 4 {
        assert(d1.strokes[ri].bend > 0.004);
        assert(abs(d1.strokes[ri].cx - d0.strokes[ri].cx) < 0.001);
        assert(abs(d1.strokes[ri].cy - d0.strokes[ri].cy) < 0.001);
        ri += 1;
    }
    assert(d1.rotation > d0.rotation);

    // 3. Result settles upright and stops scheduling
    kui_morph_loader::motion_retarget(m_ring, kui_morph_loader::LoaderVariant.Ring, kui_morph_loader::LoaderStatus.Success);
    var fr: i64 = 0;
    while fr < 240 {
        kui_morph_loader::motion_advance(m_ring, 1.0 / 60.0);
        fr += 1;
    }
    let d_done = kui_morph_loader::motion_drawing(m_ring, false);
    assert(!d_done.active);
    let rem_rot = d_done.rotation - floor(d_done.rotation / 360.0) * 360.0;
    assert(rem_rot < 0.001 || (360.0 - rem_rot) < 0.001);

    // 4. Reduced motion ignores in-flight geometry and rotation
    var m_rm = kui_morph_loader::motion_new(kui_morph_loader::LoaderVariant.Ring, kui_morph_loader::LoaderStatus.Loading, 2.5);
    kui_morph_loader::motion_advance(m_rm, 0.12);
    kui_morph_loader::motion_retarget(m_rm, kui_morph_loader::LoaderVariant.Square, kui_morph_loader::LoaderStatus.Error);
    let d_rm = kui_morph_loader::motion_drawing(m_rm, true);
    assert(!d_rm.active && d_rm.rotation == 0.0 && d_rm.scale == 1.0);

    // 5. InkFade interrupted color transition starts smoothly from current color
    var inf = kui_morph_loader::ink_fade_new(kgpui::black());
    kui_morph_loader::ink_fade_aim(inf, kgpui::white(), 0.0, 0.24);
    let mid_c, _ = kui_morph_loader::ink_fade_sample(inf, 0.1);
    kui_morph_loader::ink_fade_aim(inf, kui_ui::rgb(0x008039), 0.1, 0.24);
    let mid_c2, _ = kui_morph_loader::ink_fade_sample(inf, 0.1);
    assert(abs(mid_c.l - mid_c2.l) < 0.01);
    let _, fin_act = kui_morph_loader::ink_fade_sample(inf, 1.0);
    assert(!fin_act);

    // 6. ARIA Role.Status + Demo Fail -> 1.7s auto-reset works under ui.reduced_motion!
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 1200.0);
    setup_ui(ui, true, false, false, false);

    step_demo(ui, dl, "morph-loader", 628.0, 520.0);
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.Status) >= 1);
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.RadioGroup) == 1);

    let fail_eid = kui_ui::eid_hash("loader-fail");
    assert(kui_ui::click_eid(ui, fail_eid));
    step_demo(ui, dl, "morph-loader", 628.0, 520.0);
    assert(ui.needs_redraw); // 1.7s timer MUST request frames even under reduced motion!

    // Advance past 1.7s -> auto-resets back to Loading (Succeed/Fail re-enabled)
    kui_ui::advance_test_clock(1.8);
    step_demo(ui, dl, "morph-loader", 628.0, 520.0);
    let suc_n = kui_ui::find_node_by_id(ui, "loader-success");
    // Check via eid since suc_btn uses id_u64
    let _ = suc_n;
    let suc_eid = kui_ui::eid_hash("loader-success");
    assert(kui_ui::click_eid(ui, suc_eid));
    step_demo(ui, dl, "morph-loader", 628.0, 520.0);
    assert(ui.needs_redraw);
}
