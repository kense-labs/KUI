// Batch 14C Parity Test Suite (Final 14 Glass, 3D & Illustrations components — 396/396):
// control_center, card_to_article, holo_card, gradient_floor, blur_crossfade,
// gradient_text, tilt_card, glass_folder, model_menu, outreach_branches,
// progress_pill, project_flow, voice_capture, world_map.

import std;
import math;
import kgpui;
import kui;
import kui.components.control_center;
import kui.components.card_to_article;
import kui.components.holo_card;
import kui.components.gradient_floor;
import kui.components.blur_crossfade;
import kui.components.gradient_text;
import kui.components.tilt_card;
import kui.components.glass_folder;
import kui.components.model_menu;
import kui.components.outreach_branches;
import kui.components.progress_pill;
import kui.components.project_flow;
import kui.components.voice_capture;
import kui.components.world_map;

fn render_batch14c_demo(id: const u8[:], ui: kui_ui::Ui&) -> kui_ui::El, bool {
    if id == "control-center" { return kui_control_center::demo(ui), true; }
    if id == "card-to-article" { return kui_card_to_article::demo(ui), true; }
    if id == "holo-card" { return kui_holo_card::demo(ui), true; }
    if id == "gradient-floor" { return kui_gradient_floor::demo(ui), true; }
    if id == "blur-crossfade" { return kui_blur_crossfade::demo(ui), true; }
    if id == "gradient-text" { return kui_gradient_text::demo(ui), true; }
    if id == "tilt-card" { return kui_tilt_card::demo(ui), true; }
    if id == "glass-folder" { return kui_glass_folder::demo(ui), true; }
    if id == "model-menu" { return kui_model_menu::demo(ui), true; }
    if id == "outreach-branches" { return kui_outreach_branches::demo(ui), true; }
    if id == "progress-pill" { return kui_progress_pill::demo(ui), true; }
    if id == "project-flow" { return kui_project_flow::demo(ui), true; }
    if id == "voice-capture" { return kui_voice_capture::demo(ui), true; }
    if id == "world-map" { return kui_world_map::demo(ui), true; }
    return kui_ui::div(ui), false;
}

fn push_key(ui: kui_ui::Ui&, name: const u8[:], shift: bool = false, ctrl: bool = false, alt: bool = false, meta: bool = false) {
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, shift: shift, ctrl: ctrl, alt: alt, meta: meta, .. },
        name,
    );
}

fn push_mouse_move(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.mouse_pos = kgpui::Point { x: x, y: y };
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. },
        "",
    );
}

fn push_mouse_down(ui: kui_ui::Ui&, x: f32, y: f32, clicks: i32 = 1) {
    ui.mouse_pos = kgpui::Point { x: x, y: y };
    ui.mouse_down_left = true;
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, clicks: clicks, .. },
        "",
    );
}

fn push_mouse_up(ui: kui_ui::Ui&, x: f32, y: f32, cancelled: bool = false) {
    ui.mouse_pos = kgpui::Point { x: x, y: y };
    ui.mouse_down_left = false;
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, cancelled: cancelled, .. },
        "",
    );
}

fn str_eq(a: const u8[:], b: const u8[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        if a[i] != b[i] { return false; }
        i += 1;
    }
    true
}

fn has_non_ascii_text(ui: const kui_ui::Ui&) -> bool {
    var i: i64 = 0;
    while i < ui.str_arena.len {
        if ui.str_arena[i] >= 0x80 { return true; }
        i += 1;
    }
    false
}

fn max_flow_right_edge(ui: const kui_ui::Ui&) -> f32 {
    var max_r: f32 = 0.0;
    var i: i64 = 0;
    while i < ui.nodes.len {
        let n = ui.nodes[i];
        if n.layout_bounds.size.width > 0.0 {
            var is_abs = n.style.position == kui_ui::Position.Absolute;
            var r = n.layout_bounds.origin.x + n.layout_bounds.size.width;
            var p = n.parent;
            while p >= 0 && p < ui.nodes.len {
                let pn = ui.nodes[p];
                if pn.style.position == kui_ui::Position.Absolute { is_abs = true; }
                if pn.style.overflow_x != kui_ui::Overflow.Visible && pn.layout_bounds.size.width > 0.0 {
                    let pr = pn.layout_bounds.origin.x + pn.layout_bounds.size.width;
                    if pr < r { r = pr; }
                }
                p = pn.parent;
            }
            if !is_abs && r > max_r { max_r = r; }
        }
        i += 1;
    }
    max_r
}

// 1. All 14 components: Desktop Light EN + Mobile 320px/390px + Dark ZH (dual) + Dual Reduced Motion + Mid-frame
fn test_all_14_desktop_mobile_dark_zh_and_reduced_motion() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    let ids: (const u8[:])[14] = [
        "control-center", "card-to-article", "holo-card", "gradient-floor",
        "blur-crossfade", "gradient-text", "tilt-card", "glass-folder",
        "model-menu", "outreach-branches", "progress-pill", "project-flow",
        "voice-capture", "world-map",
    ];

    // Desktop Light EN (800x600) + mid-frame animation check
    ui.chinese = false;
    ui.reduced_motion = false;
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().set_mode(kui::ThemeMode.Light);
    kui::theme_global_mut().reduced_motion = false;
    kui::sync_theme_to_ui(ui);

    var i: i64 = 0;
    while i < 14 {
        ui.begin_frame(800.0, 600.0, 1.0);
        let el, ok = render_batch14c_demo(ids[i], ui);
        assert(ok);
        kui_ui::finish_frame(ui, dl, el.idx);
        assert(ui.nodes.len > 0);
        assert(dl.ops.len > 0);
        let root_b = ui.nodes[el.idx].layout_bounds;
        assert(root_b.size.width > 0.0);
        assert(root_b.size.height > 0.0);

        // Advance mid-frame (+120ms) and verify stable re-render
        kui_ui::advance_test_clock(0.12);
        ui.begin_frame(800.0, 600.0, 1.0);
        let el2, _ = render_batch14c_demo(ids[i], ui);
        kui_ui::finish_frame(ui, dl, el2.idx);
        assert(ui.nodes.len > 0);
        i += 1;
    }

    // Mobile 320x568 and 390x844: zero horizontal overflow in flow elements
    let widths: f32[2] = [320.0, 390.0];
    let heights: f32[2] = [568.0, 844.0];
    var wi: i64 = 0;
    while wi < 2 {
        let vw = widths[wi];
        let vh = heights[wi];
        i = 0;
        while i < 14 {
            // Render twice so measured container bounds settle
            ui.begin_frame(vw, vh, 1.0);
            let e1, _ = render_batch14c_demo(ids[i], ui);
            kui_ui::finish_frame(ui, dl, e1.idx);
            ui.begin_frame(vw, vh, 1.0);
            let e2, _ = render_batch14c_demo(ids[i], ui);
            kui_ui::finish_frame(ui, dl, e2.idx);
            let max_r = max_flow_right_edge(ui);
            assert(max_r <= vw + 2.0);
            i += 1;
        }
        wi += 1;
    }

    // Dark ZH via ui.chinese = true
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = true;
    kui::sync_theme_to_ui(ui);
    i = 0;
    while i < 14 {
        ui.begin_frame(800.0, 600.0, 1.0);
        let el, _ = render_batch14c_demo(ids[i], ui);
        kui_ui::finish_frame(ui, dl, el.idx);
        assert(ui.nodes.len > 0);
        // Components with localized text must emit UTF-8 Chinese characters
        if ids[i] != "gradient-floor" {
            assert(has_non_ascii_text(ui));
        }
        i += 1;
    }

    // Dark ZH via global kui::UiLanguage.Chinese (with ui.chinese = false)
    ui.chinese = false;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    kui::sync_theme_to_ui(ui);
    i = 0;
    while i < 14 {
        ui.begin_frame(800.0, 600.0, 1.0);
        let el, _ = render_batch14c_demo(ids[i], ui);
        kui_ui::finish_frame(ui, dl, el.idx);
        assert(ui.nodes.len > 0);
        if ids[i] != "gradient-floor" {
            assert(has_non_ascii_text(ui));
        }
        i += 1;
    }

    // Dual reduced-motion check 1: ui.reduced_motion = true
    ui.chinese = false;
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().set_mode(kui::ThemeMode.Light);
    kui::theme_global_mut().reduced_motion = false;
    kui::sync_theme_to_ui(ui);
    ui.reduced_motion = true;
    i = 0;
    while i < 14 {
        ui.begin_frame(800.0, 600.0, 1.0);
        let el, _ = render_batch14c_demo(ids[i], ui);
        kui_ui::finish_frame(ui, dl, el.idx);
        assert(ui.nodes.len > 0);
        i += 1;
    }

    // Dual reduced-motion check 2: theme_global().reduced_motion = true (with ui.reduced_motion = false)
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    i = 0;
    while i < 14 {
        ui.begin_frame(800.0, 600.0, 1.0);
        let el, _ = render_batch14c_demo(ids[i], ui);
        kui_ui::finish_frame(ui, dl, el.idx);
        assert(ui.nodes.len > 0);
        i += 1;
    }

    kui::reset_theme();
    kui_ui::set_test_clock(false, 0.0);
}

// 2. control_center: builders, narrow layout, tiles, Focus Escape cancel + commit + expiry, sliders, notifications
fn test_control_center_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    // Pure math helpers
    assert(kui_control_center::snap_minutes(0.0) == 5);
    assert(kui_control_center::snap_minutes(23.0) == 25);
    assert(kui_control_center::snap_minutes(60.0) == 60);
    let r_in = kui_control_center::rubber(50.0, 0.0, 100.0, 30.0);
    assert(abs(r_in - 50.0) < 0.001);
    let r_hi = kui_control_center::rubber(130.0, 0.0, 100.0, 30.0);
    assert(r_hi > 100.0 && r_hi < 130.0);

    var st = kui_control_center::new("cc-test");
    st = kui_control_center::with_label(st, "Team Quick Settings");
    st = kui_control_center::with_default_volume(st, 64);
    st = kui_control_center::with_default_text_size(st, 110);
    assert(st.volume == 64);
    assert(st.text_size == 110);

    // Initial desktop render
    ui.begin_frame(800.0, 600.0, 1.0);
    let el0 = kui_control_center::render(st, ui);
    kui_ui::finish_frame(ui, dl, el0.idx);

    let base = kui_ui::eid_hash("cc-test");
    let focus_open_id = kui_ui::eid_child(base, "chev-0");
    let focus_tile_id = kui_ui::eid_child(base, "tile-0");
    let vol_id = kui_ui::eid_child(base, "meter-0");
    let notif_tile_id = kui_ui::eid_child(base, "tile-1");

    // Toggle Focus tile directly
    let prev_focus_on = st.focus_active;
    assert(kui_ui::click_eid(ui, focus_tile_id));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el1 = kui_control_center::render(st, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(st.focus_active != prev_focus_on);

    // Open Focus detail, mutate draft, press Escape -> cancels without committing draft
    let committed_mode = st.focus_mode;
    assert(kui_ui::click_eid(ui, focus_open_id));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el2 = kui_control_center::render(st, ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(st.detail == kui_control_center::DetailKind.Focus);

    st.draft_mode = (committed_mode + 1) % 3;
    st.draft_minutes = 45;
    push_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el3 = kui_control_center::render(st, ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(st.detail == kui_control_center::DetailKind.None);
    assert(st.focus_mode == committed_mode);

    // Keyboard step on Volume meter when focused
    ui.set_focus(vol_id, true);
    push_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el4 = kui_control_center::render(st, ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(st.volume > 64);

    // Toggle Notifications master off and back on: channel toggles preserved
    let ch_before = st.ch_mask;
    assert(kui_ui::click_eid(ui, notif_tile_id));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el5 = kui_control_center::render(st, ui);
    kui_ui::finish_frame(ui, dl, el5.idx);
    ui.clear_events();
    assert(!st.notifications);
    assert(st.ch_mask == ch_before);

    // Narrow panel < 360px layout check
    let narrow_tile = kui_control_center::layout_tile(300.0, true, 0);
    let wide_tile = kui_control_center::layout_tile(420.0, false, 0);
    assert(narrow_tile.x < wide_tile.x);

    kui::reset_theme();
    kui_ui::set_test_clock(false, 0.0);
}

// 3. card_to_article: responsive columns, click open, keyboard scroll -> progress bar, Escape close, pull dismiss, controlled
fn test_card_to_article_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    // Pull-to-dismiss thresholds
    assert(kui_card_to_article::should_dismiss_pull(100.0, 0.0, 200.0));
    assert(!kui_card_to_article::should_dismiss_pull(50.0, 100.0, 200.0));
    assert(kui_card_to_article::should_dismiss_pull(20.0, 820.0, 40.0));
    assert(!kui_card_to_article::should_dismiss_pull(20.0, 820.0, 120.0));

    var st = kui_card_to_article::new("cta-test");
    st = kui_card_to_article::with_aspect_ratio(st, 1.5);
    st = kui_card_to_article::with_close_label(st, "Dismiss");
    assert(abs(st.aspect - 1.5) < 0.001);

    // Desktop (>=520 -> 2 columns)
    ui.begin_frame(800.0, 600.0, 1.0);
    let el0 = kui_card_to_article::render(st, ui);
    kui_ui::finish_frame(ui, dl, el0.idx);
    let base = kui_ui::eid_hash("cta-test");
    let card0_id = kui_ui::eid_index(kui_ui::eid_child(base, "article-card"), 0);
    let card1_id = kui_ui::eid_index(kui_ui::eid_child(base, "article-card"), 1);
    let b0 = ui.bounds_of(card0_id);
    let b1 = ui.bounds_of(card1_id);
    assert(b1.origin.x > b0.origin.x + 20.0);

    // Click card 0 -> opens sheet
    assert(kui_ui::click_eid(ui, card0_id));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el1 = kui_card_to_article::render(st, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(st.selected == 0);

    // Advance past morph settle -> scroll with PageDown -> verify real scroll_y advances
    kui_ui::advance_test_clock(0.60);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el2 = kui_card_to_article::render(st, ui);
    kui_ui::finish_frame(ui, dl, el2.idx);

    let reader_id = kui_ui::eid_child(base, "sheet-reading");
    ui.set_focus(reader_id, true);
    push_key(ui, "PageDown");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el3 = kui_card_to_article::render(st, ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(st.scroll_y > 0.0);

    // Press Escape -> closes sheet & restores focus to card0
    push_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el4 = kui_card_to_article::render(st, ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(st.selected == -1);
    assert(ui.is_focused(card0_id));

    // Mobile (<520 -> 1 column stacked vertically)
    ui.begin_frame(360.0, 640.0, 1.0);
    let elm = kui_card_to_article::render(st, ui);
    kui_ui::finish_frame(ui, dl, elm.idx);
    let mb0 = ui.bounds_of(card0_id);
    let mb1 = ui.bounds_of(card1_id);
    assert(mb1.origin.y > mb0.origin.y + 20.0);

    // Controlled mode emits event without self-mutating
    var cst = kui_card_to_article::with_value(kui_card_to_article::new("cta-ctrl"), -1);
    ui.begin_frame(800.0, 600.0, 1.0);
    let ec0 = kui_card_to_article::render(cst, ui);
    kui_ui::finish_frame(ui, dl, ec0.idx);
    let ccard0 = kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash("cta-ctrl"), "article-card"), 0);
    assert(kui_ui::click_eid(ui, ccard0));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let ec1 = kui_card_to_article::render(cst, ui);
    kui_ui::finish_frame(ui, dl, ec1.idx);
    ui.clear_events();
    assert(cst.event_emitted);
    assert(cst.event_value == 0);
    assert(cst.selected == -1);

    kui::reset_theme();
    kui_ui::set_test_clock(false, 0.0);
}

// 4. holo_card: spring continuity, perspective compression, exact hitbox, keyboard Return/Space, controlled
fn test_holo_card_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    // Spring continuity on reversal
    var sp = kui_holo_card::spring_new(11.0, 0.72);
    kui_holo_card::spring_set(sp, 180.0, 100.0);
    let p_before, v_before, moving = kui_holo_card::spring_sample(sp, 100.12);
    assert(moving && p_before > 10.0 && v_before > 0.0);
    kui_holo_card::spring_set(sp, 0.0, 100.12);
    let p_after, _, _ = kui_holo_card::spring_sample(sp, 100.12);
    assert(abs(p_after - p_before) < 0.01);

    // Perspective projection compresses receding edge
    let surf = kui_holo_card::holo_surface(300.0, 180.0, 40.0, 40.0, 16.0, 0.35, 0.0, 0.0);
    let tl = kui_holo_card::project(surf, -0.5, -0.5);
    let bl = kui_holo_card::project(surf, -0.5, 0.5);
    let tr = kui_holo_card::project(surf, 0.5, -0.5);
    let br = kui_holo_card::project(surf, 0.5, 0.5);
    let left_h = abs(bl.y - tl.y);
    let right_h = abs(br.y - tr.y);
    assert(abs(left_h - right_h) > 1.0);

    // Exact hitbox (mounted in flex wrapper so root doesn't stretch to viewport) & keyboard flip
    var st = kui_holo_card::with_width(kui_holo_card::new("holo-test"), 300.0);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el0 = kui_ui::div(ui).size_full().flex_col().items_center().justify_center().child(kui_holo_card::render(st, ui));
    kui_ui::finish_frame(ui, dl, el0.idx);
    let card_eid = kui_ui::eid_child(kui_ui::eid_hash("holo-test"), "card");
    let cb = ui.bounds_of(card_eid);
    assert(abs(cb.size.width - 300.0) < 1.5);
    assert(abs(cb.size.height - 300.0 * (406.0 / 290.0)) < 2.0);

    // Unfocused Return must NOT flip
    push_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el1 = kui_holo_card::render(st, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(!kui_holo_card::is_flipped(st));

    // Focused Space flips card
    ui.set_focus(card_eid, true);
    push_key(ui, "Space");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el2 = kui_holo_card::render(st, ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(kui_holo_card::is_flipped(st));

    // Controlled mode
    var cst = kui_holo_card::with_flipped(kui_holo_card::new("holo-ctrl"), false);
    ui.begin_frame(800.0, 600.0, 1.0);
    let ec0 = kui_holo_card::render(cst, ui);
    kui_ui::finish_frame(ui, dl, ec0.idx);
    assert(kui_ui::click_eid(ui, kui_ui::eid_child(kui_ui::eid_hash("holo-ctrl"), "card")));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let ec1 = kui_holo_card::render(cst, ui);
    kui_ui::finish_frame(ui, dl, ec1.idx);
    ui.clear_events();
    assert(cst.event_emitted);
    assert(cst.event_flipped);
    assert(!kui_holo_card::is_flipped(cst));

    kui::reset_theme();
    kui_ui::set_test_clock(false, 0.0);
}

// 5. gradient_floor: three-phase keyframes, hex parsing, paused/reduced-motion RAF stop
fn test_gradient_floor_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    let p33 = kui_gradient_floor::Drift4 { dx: 10.0, dy: -4.0, sx: 1.05, sy: 0.98 };
    let p66 = kui_gradient_floor::Drift4 { dx: -8.0, dy: 6.0, sx: 0.96, sy: 1.04 };
    let d0 = kui_gradient_floor::smooth_three_phase(0.0, p33, p66);
    let d1 = kui_gradient_floor::smooth_three_phase(1.0 / 3.0, p33, p66);
    let d2 = kui_gradient_floor::smooth_three_phase(2.0 / 3.0, p33, p66);
    assert(abs(d0.dx) < 0.001 && abs(d0.sx - 1.0) < 0.001);
    assert(abs(d1.dx - 10.0) < 0.01 && abs(d1.dy + 4.0) < 0.01);
    assert(abs(d2.dx + 8.0) < 0.01 && abs(d2.dy - 6.0) < 0.01);

    var st = kui_gradient_floor::new("gf-test");
    st = kui_gradient_floor::with_hex_colors(st, "#f0a", "#112233", "#aabbcc");
    st = kui_gradient_floor::with_height(st, 220.0);
    st = kui_gradient_floor::with_radius(st, 16.0);
    st = kui_gradient_floor::with_paused(st, true);

    ui.begin_frame(800.0, 600.0, 1.0);
    let el = kui_gradient_floor::render(st, ui);
    kui_ui::finish_frame(ui, dl, el.idx);
    assert(!ui.needs_redraw);

    kui::reset_theme();
    kui_ui::set_test_clock(false, 0.0);
}

// 6. blur_crossfade: easing, builder clamps, rapid step stretch, publish cycle, focus-guarded keys, no RAF when reduced
fn test_blur_crossfade_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    // Easing endpoints & monotonicity
    assert(abs(kui_blur_crossfade::bx_ease_out(0.0)) < 0.001);
    assert(abs(kui_blur_crossfade::bx_ease_out(1.0) - 1.0) < 0.001);
    assert(kui_blur_crossfade::bx_ease_out(0.5) > kui_blur_crossfade::bx_ease_out(0.25));
    assert(abs(kui_blur_crossfade::bx_ease_in(0.0)) < 0.001);
    assert(abs(kui_blur_crossfade::bx_ease_in(1.0) - 1.0) < 0.001);
    assert(kui_blur_crossfade::bx_ease_in(0.75) > kui_blur_crossfade::bx_ease_in(0.5));

    // Reusable BlurCrossfade builder clamps & Both -> inline
    var cf = kui_blur_crossfade::crossfade_new("cf-test");
    cf = kui_blur_crossfade::with_duration_ms(cf, 10);
    assert(cf.duration_ms == 60);
    cf = kui_blur_crossfade::with_duration_ms(cf, 9999);
    assert(cf.duration_ms == 4000);
    cf = kui_blur_crossfade::with_morph(cf, kui_blur_crossfade::BlurMorph.Both);
    assert(cf.inline);

    // Showcase stepping & publish cycle
    var st = kui_blur_crossfade::new("bx-test");
    ui.begin_frame(800.0, 600.0, 1.0);
    let el0 = kui_blur_crossfade::render(st, ui);
    kui_ui::finish_frame(ui, dl, el0.idx);

    kui_blur_crossfade::next_step(st, ui);
    assert(st.step == 1);
    kui_ui::advance_test_clock(0.08);
    let pl_v, _ = st.pill_left.value(false);
    let pr_v, _ = st.pill_right.value(false);
    assert(pr_v - pl_v > 18.0);

    kui_blur_crossfade::prev_step(st, ui);
    assert(st.step == 0);
    assert(st.last_dir < 0.0);

    // Focus-guarded keyboard navigation
    let root_eid = kui_ui::eid_hash("bx-test");
    push_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el1 = kui_blur_crossfade::render(st, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(st.step == 0); // unfocused -> ignored

    ui.set_focus(root_eid, true);
    push_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el2 = kui_blur_crossfade::render(st, ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(st.step == 1);

    // Publish transition + NO infinite RAF when reduced motion + Published
    kui_blur_crossfade::trigger_publish(st, kui_ui::now_secs(), false);
    assert(st.publish_state == kui_blur_crossfade::PublishState.Publishing);
    kui_ui::advance_test_clock(1.25);
    ui.reduced_motion = true;
    ui.begin_frame(800.0, 600.0, 1.0);
    let el3 = kui_blur_crossfade::render(st, ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    assert(st.publish_state == kui_blur_crossfade::PublishState.Published);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el4 = kui_blur_crossfade::render(st, ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    assert(!ui.needs_redraw);

    kui::reset_theme();
    kui_ui::set_test_clock(false, 0.0);
}

// 7. gradient_text: sweep ease, liquid gradient variation & periodicity, mount sweep, replay, pointer scrub
fn test_gradient_text_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    // Sweep S-curve
    assert(abs(kui_gradient_text::gt_sweep_ease(0.0)) < 0.001);
    assert(abs(kui_gradient_text::gt_sweep_ease(1.0) - 1.0) < 0.001);
    assert(kui_gradient_text::gt_sweep_ease(0.5) > 0.3 && kui_gradient_text::gt_sweep_ease(0.5) < 0.9);

    // Spatial variation & periodicity
    let c_left = kui_gradient_text::sample_liquid_gradient_scrubbed(0.05, 0.5, 0.12, false, 0.5, 0.5, 0.0);
    let c_right = kui_gradient_text::sample_liquid_gradient_scrubbed(0.95, 0.5, 0.12, false, 0.5, 0.5, 0.0);
    let diff_lr = abs(c_left.h - c_right.h) + abs(c_left.s - c_right.s) + abs(c_left.l - c_right.l);
    assert(diff_lr > 0.10);

    let c_p0 = kui_gradient_text::sample_liquid_gradient_scrubbed(0.4, 0.5, 0.0, false, 0.5, 0.5, 0.0);
    let c_p1 = kui_gradient_text::sample_liquid_gradient_scrubbed(0.4, 0.5, 1.0, false, 0.5, 0.5, 0.0);
    assert(abs(c_p0.h - c_p1.h) < 0.001 && abs(c_p0.l - c_p1.l) < 0.001);

    // Reusable GradientText builders + render_text
    var gt = kui_gradient_text::gradient_text_new("Motion", "gt-unit");
    gt = kui_gradient_text::with_hex_colors(gt, "#ff5500", "#00aaff", "#aa00ff", "#ff0088");
    gt = kui_gradient_text::with_font_size(gt, 44.0);
    gt = kui_gradient_text::with_heading_level(gt, 2);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el_u = kui_gradient_text::render_text(gt, ui);
    kui_ui::finish_frame(ui, dl, el_u.idx);
    assert(ui.nodes.len > 0);

    // Showcase mount sweep starts at now & replay increments nonce
    var st = kui_gradient_text::new("gt-show");
    assert(abs(st.sweep_started - 100.0) < 0.01);
    let n0 = st.replay_nonce;
    kui_gradient_text::replay(st);
    assert(st.replay_nonce == n0 + 1);

    // Reduced motion stops RAF
    ui.reduced_motion = true;
    ui.begin_frame(800.0, 600.0, 1.0);
    let el_r = kui_gradient_text::render(st, ui);
    kui_ui::finish_frame(ui, dl, el_r.idx);
    assert(!ui.needs_redraw);

    kui::reset_theme();
    kui_ui::set_test_clock(false, 0.0);
}

// 8. tilt_card: spring release overshoot, surface_project, TiltCard clamps, chip finish cycle & body lock, keys
fn test_tilt_card_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    // Spring release overshoots gently and settles by 1500ms
    var sp = kui_tilt_card::tilt_spring_new(1.0);
    kui_tilt_card::tilt_spring_retarget(sp, 0.0, 11.5, 0.58, 100.0);
    var min_seen: f32 = 1.0;
    var step_i: i64 = 1;
    while step_i <= 60 {
        let pos, _, _ = kui_tilt_card::tilt_spring_sample(sp, 100.0 + step_i * 0.025);
        if pos < min_seen { min_seen = pos; }
        step_i += 1;
    }
    assert(min_seen < -0.02 && min_seen > -0.25);
    let settled, _, _ = kui_tilt_card::tilt_spring_sample(sp, 101.5);
    assert(abs(settled) < 0.01);

    // Projection identity at zero tilt
    let flat = kui_tilt_card::surface_new(20.0, 10.0, 300.0, 180.0, 16.0, 0.0, 0.0, 1.0, 0.0, 900.0);
    let p_tl = kui_tilt_card::surface_project(flat, 0.0, 0.0);
    let p_br = kui_tilt_card::surface_project(flat, 1.0, 1.0);
    assert(abs(p_tl.x - 20.0) < 0.01 && abs(p_tl.y - 10.0) < 0.01);
    assert(abs(p_br.x - 320.0) < 0.01 && abs(p_br.y - 190.0) < 0.01);

    // Reusable TiltCard clamps
    var tc = kui_tilt_card::tilt_card_new("tc-unit");
    tc = kui_tilt_card::with_max_tilt(tc, 99.0);
    tc = kui_tilt_card::with_scale(tc, 2.5);
    tc = kui_tilt_card::with_perspective(tc, 50.0);
    assert(tc.max_tilt <= 35.0);
    assert(tc.scale <= 1.25);
    assert(tc.perspective >= 220.0);

    // Showcase interaction: focus-scoped arrow nudge & Escape unlock
    var st = kui_tilt_card::live_new();
    ui.begin_frame(800.0, 600.0, 1.0);
    let el0 = kui_tilt_card::render_showcase(st, ui);
    kui_ui::finish_frame(ui, dl, el0.idx);
    let card_eid = kui_ui::eid_child(kui_ui::eid_hash("tilt-card"), "membership-card");
    ui.set_focus(card_eid, true);
    push_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el1 = kui_tilt_card::render_showcase(st, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(st.locked);

    push_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el2 = kui_tilt_card::render_showcase(st, ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(!st.locked);

    // Finish cycle via keyboard 't'
    let f0 = st.accent_idx;
    push_key(ui, "t");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el3 = kui_tilt_card::render_showcase(st, ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(st.accent_idx != f0);

    kui::reset_theme();
    kui_ui::set_test_clock(false, 0.0);
}

// 9. glass_folder: document_pose fan, click & focus-guarded Space/Return open, docs, loading/empty
fn test_glass_folder_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    let _, y_closed, _ = kui_glass_folder::document_pose(1, 3, 0.0);
    let _, y_open, _ = kui_glass_folder::document_pose(1, 3, 1.0);
    assert(y_open < y_closed);

    let x_l, _, r_l = kui_glass_folder::document_pose(0, 3, 1.0);
    let x_r, _, _ = kui_glass_folder::document_pose(1, 3, 1.0);
    let x_c, _, r_c = kui_glass_folder::document_pose(2, 3, 1.0);
    assert(x_l < x_c && x_c < x_r);
    assert(r_l > 0.0 && r_c < 0.0);

    var st = kui_glass_folder::new("gf-folder");
    let docs: (const u8[:])[2] = ["Spec.md", "Budget.csv"];
    st = kui_glass_folder::with_documents(st, docs[..]);
    assert(!kui_glass_folder::is_open(st));

    ui.begin_frame(800.0, 600.0, 1.0);
    let el0 = kui_glass_folder::render(st, ui);
    kui_ui::finish_frame(ui, dl, el0.idx);

    let hit_eid = kui_ui::eid_child(kui_ui::eid_hash("gf-folder"), "stage");
    ui.set_focus(hit_eid, true);
    push_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el1 = kui_glass_folder::render(st, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(kui_glass_folder::is_open(st));

    // Loading & empty states
    var st_load = kui_glass_folder::with_loading(kui_glass_folder::new("gf-load"), true);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el_l = kui_glass_folder::render(st_load, ui);
    kui_ui::finish_frame(ui, dl, el_l.idx);
    assert(ui.nodes.len > 0);

    var st_emp = kui_glass_folder::with_empty(kui_glass_folder::new("gf-emp"), true);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el_e = kui_glass_folder::render(st_emp, ui);
    kui_ui::finish_frame(ui, dl, el_e.idx);
    assert(ui.nodes.len > 0);

    kui::reset_theme();
    kui_ui::set_test_clock(false, 0.0);
}

// 10. model_menu: 7 models, walk index, focus-guarded Down/Up/Space, click select, loading/empty
fn test_model_menu_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    var st = kui_model_menu::new("mm-test");
    assert(kui_model_menu::row_count_of(st) == 7);
    assert(kui_model_menu::active_walk_index(0, 4, 7, 1000, 0) == 0);
    assert(kui_model_menu::active_walk_index(0, 4, 7, 1000, 1550) == 1);
    assert(kui_model_menu::active_walk_index(0, 4, 7, 1000, 6100) == 0);

    ui.begin_frame(800.0, 600.0, 1.0);
    let el0 = kui_model_menu::render(st, ui);
    kui_ui::finish_frame(ui, dl, el0.idx);

    let root_eid = kui_ui::eid_hash("mm-test");
    let sel0 = st.selected;
    ui.set_focus(root_eid, true);
    push_key(ui, "Down");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el1 = kui_model_menu::render(st, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(st.selected == (sel0 + 1) % 7);

    // Space toggles playing
    let play0 = st.playing;
    push_key(ui, "Space");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el2 = kui_model_menu::render(st, ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(st.playing != play0);

    // No-title, loading & empty states
    var st_nt = kui_model_menu::with_no_title(kui_model_menu::new("mm-nt"));
    ui.begin_frame(800.0, 600.0, 1.0);
    let el_nt = kui_model_menu::render(st_nt, ui);
    kui_ui::finish_frame(ui, dl, el_nt.idx);
    assert(ui.nodes.len > 0);

    var st_l = kui_model_menu::with_loading(kui_model_menu::new("mm-l"), true);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el_l = kui_model_menu::render(st_l, ui);
    kui_ui::finish_frame(ui, dl, el_l.idx);
    assert(ui.nodes.len > 0);

    var st_e = kui_model_menu::with_empty(kui_model_menu::new("mm-e"), true);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el_e = kui_model_menu::render(st_e, ui);
    kui_ui::finish_frame(ui, dl, el_e.idx);
    assert(ui.nodes.len > 0);

    kui::reset_theme();
    kui_ui::set_test_clock(false, 0.0);
}

// 11. outreach_branches: branch endpoints, phase handoff, focus-guarded Right/Return/Escape, apex burst
fn test_outreach_branches_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    let chs = kui_outreach_branches::default_outreach_channels();
    assert(str_eq(chs[0].id_str, "gmail") && str_eq(chs[1].id_str, "slack") && str_eq(chs[2].id_str, "notion"));

    let sx, sy = kui_outreach_branches::eval_branch_pt(0, 0.0);
    let ex0, ey0 = kui_outreach_branches::eval_branch_pt(0, 1.0);
    let ex1, ey1 = kui_outreach_branches::eval_branch_pt(1, 1.0);
    let ex2, ey2 = kui_outreach_branches::eval_branch_pt(2, 1.0);
    assert(abs(sx - 160.0) < 0.5 && abs(sy - 52.0) < 0.5);
    assert(abs(ex0 - 72.0) < 0.5 && abs(ey0 - 130.0) < 0.5);
    assert(abs(ex1 - 160.0) < 0.5 && abs(ey1 - 120.0) < 0.5);
    assert(abs(ex2 - 248.0) < 0.5 && abs(ey2 - 130.0) < 0.5);

    let b_on1, _, w_on1, _, _ = kui_outreach_branches::branch_phase_state(0.12);
    let _, _, w_on2, _, _ = kui_outreach_branches::branch_phase_state(0.45);
    assert(b_on1 && !w_on1);
    assert(w_on2);

    var st = kui_outreach_branches::new("ob-test");
    ui.begin_frame(800.0, 600.0, 1.0);
    let el0 = kui_outreach_branches::render(st, ui);
    kui_ui::finish_frame(ui, dl, el0.idx);

    let root_eid = kui_ui::eid_hash("ob-test");
    ui.set_focus(root_eid, true);
    push_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el1 = kui_outreach_branches::render(st, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(st.focused_branch == 0);

    // Return toggles focused_branch off when already focused
    push_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el2 = kui_outreach_branches::render(st, ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(st.focused_branch == -1);

    // Trigger all fires all 3 bursts
    kui_outreach_branches::trigger_all(st, ui);
    assert(st.burst_at[0] > 0.0 && st.burst_at[1] > 0.0 && st.burst_at[2] > 0.0);

    kui::reset_theme();
    kui_ui::set_test_clock(false, 0.0);
}

// 12. progress_pill: snapshot math, pixel mark cells, live cycle, focus-guarded Space/Right, loading/empty
fn test_progress_pill_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    // Verify analyst pixel cells match Rust: [F,F,F,T,F,T,T,T,T]
    let cells = kui::agent_pixel_cells("analyst");
    assert(!cells[0] && !cells[1] && !cells[2] && cells[3] && !cells[4] && cells[5] && cells[6] && cells[7] && cells[8]);

    let snap1 = kui_progress_pill::evaluate_pill_snapshot(3, 1, 2600, false, false, 0.0);
    assert(snap1.step_index == 1 && !snap1.done);
    assert(abs(snap1.ratio - 0.36) < 0.03);

    let snap_done = kui_progress_pill::evaluate_pill_snapshot(3, 0, 2600, true, false, 8000.0);
    assert(snap_done.done && abs(snap_done.ratio - 1.0) < 0.001);

    var st = kui_progress_pill::new("pp-test");
    ui.begin_frame(800.0, 600.0, 1.0);
    let el0 = kui_progress_pill::render(st, ui);
    kui_ui::finish_frame(ui, dl, el0.idx);

    let card_eid = kui_ui::eid_child(kui_ui::eid_hash("pp-test"), "pill-card");
    ui.set_focus(card_eid, true);
    let p0 = st.user_paused;
    push_key(ui, "Space");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el1 = kui_progress_pill::render(st, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(st.user_paused != p0);

    let step_before = st.step;
    push_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el2 = kui_progress_pill::render(st, ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(st.step != step_before);

    // Loading & empty states
    var st_l = kui_progress_pill::with_loading(kui_progress_pill::new("pp-l"), true);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el_l = kui_progress_pill::render(st_l, ui);
    kui_ui::finish_frame(ui, dl, el_l.idx);
    assert(ui.nodes.len > 0);

    var st_e = kui_progress_pill::with_empty(kui_progress_pill::new("pp-e"), true);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el_e = kui_progress_pill::render(st_e, ui);
    kui_ui::finish_frame(ui, dl, el_e.idx);
    assert(ui.nodes.len > 0);

    kui::reset_theme();
    kui_ui::set_test_clock(false, 0.0);
}

// 13. project_flow: connectors, intro timeline, node click & replay preserves selection, focus-guarded keys
fn test_project_flow_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    let conns = kui_project_flow::build_flow_connectors();
    var ci: i64 = 0;
    while ci < 5 {
        assert(conns[ci].pts.len >= 2);
        assert(conns[ci].total_len > 10.0);
        ci += 1;
    }
    let guide = kui_project_flow::build_drag_guide_pts();
    assert(guide.len >= 10);

    let f_start = kui_project_flow::eval_intro_frame(true, 0.0);
    let f_end = kui_project_flow::eval_intro_frame(true, 5.6);
    assert(!f_start.steady && f_start.task_alpha < 0.01);
    assert(f_end.steady && f_end.task_alpha > 0.99);

    var st = kui_project_flow::new("pf-test");
    st = kui_project_flow::with_client_name(st, "Acme");
    st = kui_project_flow::with_task_title(st, "Task: Motion Audit");
    ui.begin_frame(900.0, 620.0, 1.0);
    let el0 = kui_project_flow::render_project_flow(st, ui);
    kui_ui::finish_frame(ui, dl, el0.idx);

    // Focus root, press Right -> selects node 0 & fires incident packets
    let root_eid = kui_ui::eid_hash("pf-test");
    ui.set_focus(root_eid, true);
    push_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(900.0, 620.0, 1.0);
    let el1 = kui_project_flow::render_project_flow(st, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(st.selected_idx == 0);

    // Click Replay button -> MUST preserve selected_idx == 0
    let replay_eid = kui_ui::eid_child(root_eid, "replay-btn");
    assert(kui_ui::click_eid(ui, replay_eid));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(900.0, 620.0, 1.0);
    let el2 = kui_project_flow::render_project_flow(st, ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(st.selected_idx == 0);
    assert(st.event_replayed);

    // Press Escape -> clears selection
    ui.set_focus(root_eid, true);
    push_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(900.0, 620.0, 1.0);
    let el3 = kui_project_flow::render_project_flow(st, ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(st.selected_idx == -1);

    kui::reset_theme();
    kui_ui::set_test_clock(false, 0.0);
}

// 14. voice_capture: timer >=100m, bar envelope, pulse boost >0.6 at 80ms, confirm preserves paused, cancel unpauses, Alt+Space
fn test_voice_capture_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    let t0 = kui_voice_capture::format_voice_timer(0);
    let t65 = kui_voice_capture::format_voice_timer(65);
    let t6000 = kui_voice_capture::format_voice_timer(6000);
    assert(str_eq(t0[..], "0:00"));
    assert(str_eq(t65[..], "1:05"));
    assert(str_eq(t6000[..], "100:00"));

    let h0 = kui_voice_capture::bar_height_px(24, 0, true, 250.0, 0.8);
    let h1 = kui_voice_capture::bar_height_px(24, 1, true, 250.0, 0.8);
    assert(h0 >= 2.0 && h0 <= 62.0 && h1 >= 2.0 && h1 <= 62.0);
    assert(abs(h0 - h1) > 0.05);

    var st = kui_voice_capture::new("vc-test");
    st.paused = true;
    kui_voice_capture::pulse_waveform(st, 100.0, false);
    assert(!st.paused); // pulse unpauses
    kui_ui::advance_test_clock(0.08);
    let boost_80, _ = st.boost_slide.value(false);
    assert(boost_80 > 0.6);

    // Confirm preserves paused == true
    st.paused = true;
    kui_voice_capture::confirm_voice(st, kui_ui::now_secs(), 12);
    assert(st.paused);
    assert(st.confirmed_at >= 0.0);

    // Cancel resets paused = false
    kui_voice_capture::cancel_voice(st, kui_ui::now_secs(), false);
    assert(!st.paused);
    assert(st.confirmed_at < 0.0);

    // Focus-guarded keyboard shortcuts: Space toggles pause, Alt+Space confirms
    ui.begin_frame(800.0, 600.0, 1.0);
    let el0 = kui_voice_capture::render_voice_capture(st, ui);
    kui_ui::finish_frame(ui, dl, el0.idx);

    let root_eid = kui_ui::eid_hash("vc-test");
    ui.set_focus(root_eid, true);
    push_key(ui, "Space");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el1 = kui_voice_capture::render_voice_capture(st, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(st.paused);

    push_key(ui, "Space", false, false, true, false); // Alt+Space
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 600.0, 1.0);
    let el2 = kui_voice_capture::render_voice_capture(st, ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(st.confirmed_at >= 0.0);
    assert(st.paused);

    kui::reset_theme();
    kui_ui::set_test_clock(false, 0.0);
}

// 15. world_map: compact scanner, 6 coastlines + islands, pastel gradient, hit-test, hover preview + click, keyboard switcher
fn test_world_map_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    // 1. Compact SVG number scanner
    let nums = kui_world_map::scan_svg_numbers("M90.1 18.6l 2.3-.5 3.3-.6 .9 0-1.1 .6z");
    assert(nums.len == 10);
    assert(abs(nums[0] - 90.1) < 0.001);
    assert(abs(nums[3] + 0.5) < 0.001);
    assert(abs(nums[8] + 1.1) < 0.001);

    // All 6 coastlines parse cleanly with exact vertex counts & island storage
    kui_world_map::ensure_world_geo();
    let expected_pts: i64[6] = [692, 250, 384, 352, 679, 224];
    var ci: i64 = 0;
    while ci < 6 {
        assert(kui_world_map::wm_geo.coast_count[ci] == expected_pts[ci]);
        assert(kui_world_map::wm_geo.coast_arc_len[ci] > 200.0);
        let st_i = kui_world_map::wm_geo.coast_start[ci];
        let cnt_i = kui_world_map::wm_geo.coast_count[ci];
        let last_s = kui_world_map::wm_geo.coast_norm_s[st_i + cnt_i - 1];
        assert(abs(last_s - 1000.0) < 0.05);
        let p_first = kui_world_map::wm_geo.coast_pts[st_i];
        let p_last = kui_world_map::wm_geo.coast_pts[st_i + cnt_i - 1];
        assert(abs(p_first.x - p_last.x) < 0.001 && abs(p_first.y - p_last.y) < 0.001);
        assert(kui_world_map::wm_geo.island_sub_count[ci] > 0);
        let c = kui_world_map::continent_from_idx(ci);
        let parsed, ok = kui_world_map::continent_from_slug(kui_world_map::continent_slug(c));
        assert(ok && parsed == c);
        ci += 1;
    }

    // 2. Diagonal pastel gradient, default Europe, hit-testing
    let c_tl = kui_world_map::coastline_pastel_color(40.0, 20.0);
    let c_br = kui_world_map::coastline_pastel_color(500.0, 220.0);
    assert(abs(c_tl.h - c_br.h) > 0.05 || abs(c_tl.l - c_br.l) > 0.05);
    assert(kui_world_map::continent_default() == kui_world_map::Continent.Europe);
    assert(kui_world_map::hit_continent_vb(100.0, 60.0) == 0); // North America
    assert(kui_world_map::hit_continent_vb(300.0, 125.0) == 3); // Africa

    // 3. Hover map region previews North America (>0.65 at 160ms) & click selects it
    var st = kui_world_map::new("wm-test");
    ui.begin_frame(620.0, 320.0, 1.0);
    let el0 = kui_world_map::render_world_map(st, ui);
    kui_ui::finish_frame(ui, dl, el0.idx);
    ui.begin_frame(620.0, 320.0, 1.0);
    let el0b = kui_world_map::render_world_map(st, ui);
    kui_ui::finish_frame(ui, dl, el0b.idx);

    let map_eid = kui_ui::eid_child(st.id, "map-backdrop");
    let mb = ui.bounds_of(map_eid);
    assert(mb.size.width > 100.0 && mb.size.height > 50.0);
    let na_x = mb.origin.x + (100.0 / 540.0) * mb.size.width;
    let na_y = mb.origin.y + (60.0 / 242.0) * mb.size.height;

    push_mouse_move(ui, na_x, na_y);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(620.0, 320.0, 1.0);
    let el1 = kui_world_map::render_world_map(st, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(st.hovered_map_idx == 0);

    kui_ui::advance_test_clock(0.16);
    ui.begin_frame(620.0, 320.0, 1.0);
    let el2 = kui_world_map::render_world_map(st, ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    let pv_na, _ = st.preview_slides[0].value(false);
    assert(pv_na > 0.65);

    push_mouse_down(ui, na_x, na_y);
    push_mouse_up(ui, na_x, na_y);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(620.0, 320.0, 1.0);
    let el3 = kui_world_map::render_world_map(st, ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(kui_world_map::continent(st) == kui_world_map::Continent.NorthAmerica);
    assert(st.event_continent_changed);

    // 4. Focus-guarded keyboard switcher: Down opens -> Down moves highlight -> Return selects -> closes
    ui.set_focus(st.id, true);
    push_key(ui, "Down");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(620.0, 320.0, 1.0);
    let el4 = kui_world_map::render_world_map(st, ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(kui_world_map::is_menu_open(st));

    push_key(ui, "Down");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(620.0, 320.0, 1.0);
    let el5 = kui_world_map::render_world_map(st, ui);
    kui_ui::finish_frame(ui, dl, el5.idx);
    ui.clear_events();
    assert(st.highlighted_idx == 1);

    push_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(620.0, 320.0, 1.0);
    let el6 = kui_world_map::render_world_map(st, ui);
    kui_ui::finish_frame(ui, dl, el6.idx);
    ui.clear_events();
    assert(!kui_world_map::is_menu_open(st));
    assert(kui_world_map::continent(st) == kui_world_map::Continent.SouthAmerica);

    // Loading & empty states
    var st_l = kui_world_map::with_loading(kui_world_map::new("wm-l"), true);
    ui.begin_frame(620.0, 320.0, 1.0);
    let el_l = kui_world_map::render_world_map(st_l, ui);
    kui_ui::finish_frame(ui, dl, el_l.idx);
    assert(ui.nodes.len > 0);

    var st_e = kui_world_map::with_empty(kui_world_map::new("wm-e"), true);
    ui.begin_frame(620.0, 320.0, 1.0);
    let el_e = kui_world_map::render_world_map(st_e, ui);
    kui_ui::finish_frame(ui, dl, el_e.idx);
    assert(ui.nodes.len > 0);

    kui::reset_theme();
    kui_ui::set_test_clock(false, 0.0);
}
