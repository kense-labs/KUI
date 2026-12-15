// Comprehensive layout, motion, interaction, accessibility, and localization tests for Switch.
// Ports Rust KUI `switch_and_empty_view_can_be_reversed` and
// `connection_switch_stretches_on_press_and_glides_from_its_current_position`,
// plus external pulse vs click/toggle semantics, keyboard press-stretch, disabled,
// reduced motion, Light EN / Dark ZH, and narrow mobile layout.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.switch;
import kui.components.action_swap;
import kui.components.empty_state;

fn render_sw(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, s: kui_switch::Switch&, w: f32 = 420.0, h: f32 = 160.0) -> bool {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el, changed = s.render(ui);
    let root = kui_ui::div(ui).size_full().flex_col().items_center().justify_center().bg(kui::paint_get().stage).child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
    changed
}

fn render_demo(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, w: f32 = 760.0, h: f32 = 520.0) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_switch::demo(ui);
    let root = kui_ui::div(ui).size_full().flex_col().items_center().justify_center().bg(kui::paint_get().stage).child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn render_action_swap_demo(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, w: f32 = 760.0, h: f32 = 520.0) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_action_swap::demo(ui);
    let root = kui_ui::div(ui).size_full().flex_col().items_center().justify_center().bg(kui::paint_get().stage).child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn render_empty_state_demo(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, w: f32 = 520.0, h: f32 = 360.0) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_empty_state::demo(ui);
    let root = kui_ui::div(ui).size_full().flex_col().items_center().justify_center().bg(kui::paint_get().stage).child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

// Find the painted 18px-tall switch thumb quad inside `area` (mirrors Rust visual test query).
fn find_thumb_quad(dl: const kui_ui::DrawList&, area: kui_ui::Bounds) -> kui_ui::QuadCmd, bool {
    for q in dl.quads {
        let c = kui_ui::center(q.rect);
        if area.contains(c) && abs(q.rect.size.height - 18.0) < 0.6 && q.corners.top_left > 0.0 {
            return q, true;
        }
    }
    return kui_ui::QuadCmd { .. }, false;
}

// Find the painted 42x24 switch track quad inside `area`.
fn find_track_quad(dl: const kui_ui::DrawList&, area: kui_ui::Bounds) -> kui_ui::QuadCmd, bool {
    for q in dl.quads {
        let c = kui_ui::center(q.rect);
        if area.contains(c) && abs(q.rect.size.width - 42.0) < 0.5 && abs(q.rect.size.height - 24.0) < 0.5 {
            return q, true;
        }
    }
    return kui_ui::QuadCmd { .. }, false;
}

// Port of Rust `apps/story/src/family_story/tests/workspace.rs::switch_and_empty_view_can_be_reversed`.
fn test_switch_and_empty_view_can_be_reversed() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);

    var s = kui_switch::new("digest", "Weekly digest", false);
    assert(!render_sw(ui, dl, s));
    assert(!s.is_checked());

    // Exact geometry, typography, ARIA, and focus ring token verification
    let eid = kui_ui::eid_hash("digest");
    let ni = kui_ui::find_node_by_id(ui, "digest");
    assert(ni >= 0);
    let node = ui.nodes[ni];
    assert(node.style.role == kgpui::Role.Switch);
    assert(node.style.tab_index == 0);
    assert(node.style.has_checked && !node.style.checked);
    assert(node.style.has_focus_ring);
    assert(kui_ui::hsla_eq(node.style.focus_ring_color, kui::theme_global().tokens.colors.focus_outline));
    assert(abs(node.style.line_height - 19.6) < 0.01);

    let hit = ui.bounds_of(eid);
    assert(abs(hit.size.height - 44.0) < 0.1);
    let track, has_track = find_track_quad(dl, hit);
    let thumb, has_thumb = find_thumb_quad(dl, hit);
    assert(has_track && has_thumb);
    assert(abs(track.corners.top_left - 12.0) < 0.1);
    assert(abs(thumb.rect.size.width - 18.0) < 0.1 && abs(thumb.rect.size.height - 18.0) < 0.1);
    assert(abs(thumb.rect.origin.x - (track.rect.origin.x + 3.0)) < 0.1);
    assert(abs(thumb.rect.origin.y - (track.rect.origin.y + 3.0)) < 0.1);
    assert(dl.texts.len >= 1);
    assert(abs(dl.texts[0].x - (track.rect.origin.x + 54.0)) < 0.1);
    assert(abs(dl.texts[0].size - 14.0) < 0.01);
    assert(abs(dl.texts[0].line_height - 19.6) < 0.01);

    // Click toggles checked -> true without showing keyboard focus ring
    assert(kui_ui::click_id(ui, "digest"));
    assert(render_sw(ui, dl, s));
    assert(s.is_checked());
    assert(!ui.is_focus_visible(eid));

    // Space toggles back -> false and shows keyboard focus_visible outline matching Rust face()
    kui_ui::press_key(ui, "Space");
    assert(render_sw(ui, dl, s));
    assert(!s.is_checked());
    assert(ui.is_focus_visible(eid));
    var saw_focus_quad = false;
    let ring = kui::theme_global().tokens.colors.focus_outline;
    for q in dl.quads {
        if q.fill.is_transparent() && q.border_widths.top > 0.0 && kui_ui::hsla_eq(q.border_color, ring) {
            saw_focus_quad = true;
        }
    }
    assert(saw_focus_quad);

    // Return also activates focused switch
    kui_ui::press_key(ui, "Return");
    assert(render_sw(ui, dl, s));
    assert(s.is_checked());

    // Custom track radius override works
    var sq = kui_switch::new("sq-sw", "Square track", false).with_track_radius(6.0);
    assert(!render_sw(ui, dl, sq));
    let sq_track, has_sq = find_track_quad(dl, ui.bounds_of(kui_ui::eid_hash("sq-sw")));
    assert(has_sq && abs(sq_track.corners.top_left - 6.0) < 0.1);

    // Second half of Rust `switch_and_empty_view_can_be_reversed`: EmptyState Create view <-> Undo
    var eui = kui_ui::Ui { .. };
    var edl = kui_ui::DrawList { .. };
    kui::init(eui);
    render_empty_state_demo(eui, edl);
    assert(kui_ui::drawlist_has_text(edl, "Create view"));
    let act_eid = kui_ui::eid_child(kui_ui::eid_hash("saved-views"), "empty-action");
    assert(kui_ui::click_eid(eui, act_eid));
    render_empty_state_demo(eui, edl);
    kui_ui::advance_test_clock(0.33);
    render_empty_state_demo(eui, edl);
    assert(kui_ui::drawlist_has_text(edl, "Undo"));
    assert(kui_ui::click_eid(eui, act_eid));
    render_empty_state_demo(eui, edl);
    kui_ui::advance_test_clock(0.33);
    render_empty_state_demo(eui, edl);
    assert(kui_ui::drawlist_has_text(edl, "Create view"));

    kui_ui::set_test_clock(false);
}

// Port of Rust `apps/story/src/family_story/tests.rs::connection_switch_stretches_on_press_and_glides_from_its_current_position`
// plus keyboard Space/Return hold press-stretch verification.
fn test_connection_switch_stretches_on_press_and_glides_from_its_current_position() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::init(ui);
    kui_ui::set_test_clock(true, 5.0);

    render_action_swap_demo(ui, dl);
    let eid = kui_ui::eid_hash("connection");
    let hit = ui.bounds_of(eid);
    assert(hit.size.width > 0.0 && abs(hit.size.height - 44.0) < 0.1);

    let t0, ok0 = find_thumb_quad(dl, hit);
    assert(ok0);
    let left = t0.rect.origin.x;
    let width = t0.rect.size.width;
    assert(abs(width - 18.0) < 0.1);

    // Mouse down and hold 320ms -> thumb stretches by ~5px (width > 21.0) while left stays anchored
    let c = kui_ui::center(hit);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: c.x, y: c.y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: c.x, y: c.y, button: 1, clicks: 1, .. }, "");
    render_action_swap_demo(ui, dl);
    kui_ui::advance_test_clock(0.32);
    render_action_swap_demo(ui, dl);
    let held, ok_held = find_thumb_quad(dl, hit);
    assert(ok_held);
    assert(abs(held.rect.origin.x - left) < 1.0 && held.rect.size.width > 21.0 && held.rect.size.width > width + 3.0);

    // Mouse up releases press & triggers 0.30s Slide; at 100ms thumb is mid-flight
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: c.x, y: c.y, button: 1, clicks: 1, .. }, "");
    render_action_swap_demo(ui, dl);
    kui_ui::advance_test_clock(0.10);
    render_action_swap_demo(ui, dl);
    let mid, ok_mid = find_thumb_quad(dl, hit);
    assert(ok_mid);
    let moving = mid.rect.origin.x;
    assert(moving > left + 1.0 && moving < left + 17.0);

    // Mid-flight click reverses smoothly from current position without jumping back to 0 or 1
    assert(kui_ui::click_id(ui, "connection"));
    render_action_swap_demo(ui, dl);
    let rev, ok_rev = find_thumb_quad(dl, hit);
    assert(ok_rev);
    assert(abs(rev.rect.origin.x - moving) <= 1.0);

    // 800ms later thumb settles cleanly back to initial position & width
    kui_ui::advance_test_clock(0.80);
    render_action_swap_demo(ui, dl);
    let done, ok_done = find_thumb_quad(dl, hit);
    assert(ok_done);
    assert(abs(done.rect.origin.x - left) < 0.05 && abs(done.rect.size.width - width) < 0.05);

    // Keyboard Space hold stretches thumb while focused, releases cleanly on KeyUp, toggles once
    var kb_ui = kui_ui::Ui { .. };
    var kb_dl = kui_ui::DrawList { .. };
    kui::init(kb_ui);
    var sw = kui_switch::new("kb-sw", "Keyboard hold", false);
    assert(!render_sw(kb_ui, kb_dl, sw));
    let kb_eid = kui_ui::eid_hash("kb-sw");
    let kb_hit = kb_ui.bounds_of(kb_eid);
    kb_ui.set_focus(kb_eid, true);

    // Hold Space down across frames
    kb_ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, .. }, "Space");
    assert(render_sw(kb_ui, kb_dl, sw));
    assert(sw.is_checked());
    kui_ui::advance_test_clock(0.25);
    assert(!render_sw(kb_ui, kb_dl, sw));
    let kb_held, ok_kbh = find_thumb_quad(kb_dl, kb_hit);
    assert(ok_kbh && kb_held.rect.size.width > 21.0);

    // Release Space -> does not double-toggle, thumb un-stretches back to 18px
    kb_ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyUp, .. }, "Space");
    assert(!render_sw(kb_ui, kb_dl, sw));
    assert(sw.is_checked());
    kui_ui::advance_test_clock(0.80);
    assert(!render_sw(kb_ui, kb_dl, sw));
    let kb_rel, ok_kbr = find_thumb_quad(kb_dl, kb_hit);
    assert(ok_kbr && abs(kb_rel.rect.size.width - 18.0) < 0.05);

    // Return hold also stretches while focused, and blur clears press-stretch immediately
    kb_ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, .. }, "Return");
    assert(render_sw(kb_ui, kb_dl, sw));
    assert(!sw.is_checked());
    kui_ui::advance_test_clock(0.25);
    assert(!render_sw(kb_ui, kb_dl, sw));
    let ret_held, ok_rh = find_thumb_quad(kb_dl, kb_hit);
    assert(ok_rh && ret_held.rect.size.width > 21.0);
    kb_ui.clear_focus();
    assert(!render_sw(kb_ui, kb_dl, sw));
    kui_ui::advance_test_clock(0.60);
    assert(!render_sw(kb_ui, kb_dl, sw));
    let blur_rel, ok_br = find_thumb_quad(kb_dl, kb_hit);
    assert(ok_br && abs(blur_rel.rect.size.width - 18.0) < 0.05);

    kui_ui::set_test_clock(false);
}

// Programmatic set_checked triggers 0.34s external pulse (1 + 0.16 * sin(PI * phase)),
// whereas click and toggle() do NOT trigger the external pulse. Also verifies hover & fade blends.
fn test_programmatic_set_checked_external_pulse_vs_toggle_and_click() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 10.0);

    var s = kui_switch::new("sync", "Auto sync", false);
    assert(!render_sw(ui, dl, s));
    let eid = kui_ui::eid_hash("sync");
    let hit = ui.bounds_of(eid);

    let init_thumb, ok_it = find_thumb_quad(dl, hit);
    assert(ok_it && abs(init_thumb.rect.size.width - 18.0) < 0.05);

    // 1. Programmatic set_checked(true) triggers the 0.34s external pulse
    s.set_checked(true);
    assert(!render_sw(ui, dl, s));
    assert(s.is_checked() && ui.needs_redraw);
    kui_ui::advance_test_clock(0.17); // phase = 0.5 -> sin(PI/2) = 1.0 -> pulse = 1.16 -> w = 20.88
    assert(!render_sw(ui, dl, s));
    let pulsed, ok_p = find_thumb_quad(dl, hit);
    assert(ok_p && abs(pulsed.rect.size.width - 18.0 * 1.16) < 0.15);

    // Past 0.34s pulse settles cleanly back to 18.0px
    kui_ui::advance_test_clock(0.65);
    assert(!render_sw(ui, dl, s));
    let settled, ok_s = find_thumb_quad(dl, hit);
    assert(ok_s && abs(settled.rect.size.width - 18.0) < 0.05);

    // Redundant set_checked(true) is a no-op with zero pulse
    s.set_checked(true);
    assert(!render_sw(ui, dl, s));
    kui_ui::advance_test_clock(0.17);
    assert(!render_sw(ui, dl, s));
    let noop_t, ok_np = find_thumb_quad(dl, hit);
    assert(ok_np && abs(noop_t.rect.size.width - 18.0) < 0.05);

    // 2. Programmatic toggle() (0-arg) flips state WITHOUT triggering external pulse
    s.toggle();
    assert(!render_sw(ui, dl, s));
    assert(!s.is_checked());
    kui_ui::advance_test_clock(0.17);
    assert(!render_sw(ui, dl, s));
    let tog0, ok_t0 = find_thumb_quad(dl, hit);
    assert(ok_t0 && abs(tog0.rect.size.width - 18.0) < 0.05);
    kui_ui::advance_test_clock(0.80);
    assert(!render_sw(ui, dl, s));

    // 3. Programmatic toggle(true) (1-arg) flips state WITHOUT triggering external pulse
    s.toggle(true);
    assert(!render_sw(ui, dl, s));
    assert(s.is_checked());
    kui_ui::advance_test_clock(0.17);
    assert(!render_sw(ui, dl, s));
    let tog1, ok_t1 = find_thumb_quad(dl, hit);
    assert(ok_t1 && abs(tog1.rect.size.width - 18.0) < 0.05);
    kui_ui::advance_test_clock(0.80);
    assert(!render_sw(ui, dl, s));

    // 4. User click flips state WITHOUT triggering external pulse
    assert(kui_ui::click_eid(ui, eid));
    assert(render_sw(ui, dl, s));
    assert(!s.is_checked());
    kui_ui::advance_test_clock(0.17);
    assert(!render_sw(ui, dl, s));
    let clk_t, ok_ct = find_thumb_quad(dl, hit);
    assert(ok_ct && abs(clk_t.rect.size.width - 18.0) < 0.05);
    kui_ui::advance_test_clock(0.80);
    assert(!render_sw(ui, dl, s));

    // 5. Verify hover blend (0.08 * hov) on unchecked track & Light.panel -> p.inverse thumb blend
    let p = kui::paint_get();
    let off_track, ok_ot = find_track_quad(dl, hit);
    assert(ok_ot);
    // Move mouse away first so hover = 0
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: 2.0, y: 2.0, .. }, "");
    assert(!render_sw(ui, dl, s));
    kui_ui::advance_test_clock(0.60);
    assert(!render_sw(ui, dl, s));
    let idle_track, ok_idt = find_track_quad(dl, hit);
    let idle_thumb, ok_idb = find_thumb_quad(dl, hit);
    assert(ok_idt && ok_idb);
    assert(kui_ui::hsla_eq(idle_track.fill, p.hover));
    assert(kui_ui::hsla_eq(idle_thumb.fill, kui::paint_for_mode(kui::ThemeMode.Light).panel));

    // Hover switch -> track blends 0.08 * p.ink over 0.16s
    assert(kui_ui::hover_eid(ui, eid));
    assert(!render_sw(ui, dl, s));
    kui_ui::advance_test_clock(0.60);
    assert(!render_sw(ui, dl, s));
    let hov_track, ok_ht = find_track_quad(dl, hit);
    assert(ok_ht);
    let expected_hov = p.hover.blend(p.ink.opacity(0.08));
    assert(abs(hov_track.fill.l - expected_hov.l) < 0.01);
    assert(off_track.rect.size.width == 42.0);

    // 6. Mid-flight 0.24s standard_ease fade reversal preserves continuous track tint
    s.toggle(true);
    assert(!render_sw(ui, dl, s));
    kui_ui::advance_test_clock(0.08);
    assert(!render_sw(ui, dl, s));
    let mid_track, ok_mt = find_track_quad(dl, hit);
    assert(ok_mt);
    assert(mid_track.fill.l < expected_hov.l - 0.05 && mid_track.fill.l > p.bright.l + 0.05);
    s.toggle(false);
    assert(!render_sw(ui, dl, s));
    let rev_track, ok_rt = find_track_quad(dl, hit);
    assert(ok_rt);
    assert(abs(rev_track.fill.l - mid_track.fill.l) < 0.02);

    kui_ui::set_test_clock(false);
}

// Disabled switch keeps 0.50 opacity, arrow cursor, non-focusable tab_index(-1),
// and ignores clicks, pointer holds, Space, and Return.
fn test_disabled_switch_ignores_click_and_keyboard() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 3.0);

    var s = kui_switch::new("locked", "Read only", false).with_disabled(true);
    assert(!render_sw(ui, dl, s));
    let eid = kui_ui::eid_hash("locked");
    let ni = kui_ui::find_node_by_id(ui, "locked");
    assert(ni >= 0);
    assert(ui.nodes[ni].style.disabled);
    assert(ui.nodes[ni].style.tab_index == -1);
    assert(abs(ui.nodes[ni].style.opacity - 0.50) < 0.01);
    assert(ui.nodes[ni].style.cursor == kgpui::CursorStyle.Arrow);
    assert(ui.tab_stops.len == 0);

    let hit = ui.bounds_of(eid);
    let c = kui_ui::center(hit);

    // Click does nothing
    assert(kui_ui::click_eid(ui, eid));
    assert(!render_sw(ui, dl, s));
    assert(!s.is_checked());

    // Mouse down hold does not stretch thumb
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: c.x, y: c.y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: c.x, y: c.y, button: 1, clicks: 1, .. }, "");
    assert(!render_sw(ui, dl, s));
    kui_ui::advance_test_clock(0.30);
    assert(!render_sw(ui, dl, s));
    let t, ok_t = find_thumb_quad(dl, hit);
    assert(ok_t && abs(t.rect.size.width - 18.0) < 0.05);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: c.x, y: c.y, button: 1, clicks: 1, .. }, "");
    assert(!render_sw(ui, dl, s));

    // Even if focus is forced, Space and Return are ignored
    ui.set_focus(eid, true);
    kui_ui::press_key(ui, "Space");
    assert(!render_sw(ui, dl, s));
    assert(!s.is_checked());
    kui_ui::press_key(ui, "Return");
    assert(!render_sw(ui, dl, s));
    assert(!s.is_checked());

    kui_ui::set_test_clock(false);
}

// Both `ui.reduced_motion` and `theme_global().reduced_motion` settle position, tint,
// press-stretch, and external pulse immediately in 1 frame with zero animation frames requested.
fn test_reduced_motion_settles_immediately_in_one_frame() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 12.0);

    // Enable ONLY ui.reduced_motion (theme_global().reduced_motion stays false!)
    assert(!kui::disabled_motion());
    ui.reduced_motion = true;

    var s = kui_switch::new("rm-sw", "Quiet mode", false);
    assert(!render_sw(ui, dl, s));
    let eid = kui_ui::eid_hash("rm-sw");
    let hit = ui.bounds_of(eid);
    let t0, ok0 = find_thumb_quad(dl, hit);
    assert(ok0);
    let left0 = t0.rect.origin.x;

    // Click settles position across full 18px travel immediately in 1 frame
    assert(kui_ui::click_eid(ui, eid));
    assert(render_sw(ui, dl, s));
    assert(s.is_checked());
    assert(!ui.needs_redraw);
    let t1, ok1 = find_thumb_quad(dl, hit);
    assert(ok1 && abs(t1.rect.origin.x - (left0 + 18.0)) < 0.05 && abs(t1.rect.size.width - 18.0) < 0.05);

    // Pointer hold produces zero press stretch when reduced motion is active
    let c = kui_ui::center(hit);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: c.x, y: c.y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: c.x, y: c.y, button: 1, clicks: 1, .. }, "");
    assert(!render_sw(ui, dl, s));
    kui_ui::advance_test_clock(0.20);
    assert(!render_sw(ui, dl, s));
    let th, ok_th = find_thumb_quad(dl, hit);
    assert(ok_th && abs(th.rect.size.width - 18.0) < 0.05);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: c.x, y: c.y, button: 1, clicks: 1, .. }, "");
    assert(render_sw(ui, dl, s));
    assert(!s.is_checked() && !ui.needs_redraw);

    // Programmatic set_checked settles in 1 frame with zero external pulse
    s.set_checked(true);
    assert(!render_sw(ui, dl, s));
    assert(s.is_checked() && !ui.needs_redraw);
    let t2, ok2 = find_thumb_quad(dl, hit);
    assert(ok2 && abs(t2.rect.origin.x - (left0 + 18.0)) < 0.05 && abs(t2.rect.size.width - 18.0) < 0.05);

    // Also verify theme_global().reduced_motion works independently when ui.reduced_motion == false
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    s.set_checked(false);
    assert(!render_sw(ui, dl, s));
    assert(!s.is_checked() && !ui.needs_redraw);
    let t3, ok3 = find_thumb_quad(dl, hit);
    assert(ok3 && abs(t3.rect.origin.x - left0) < 0.05 && abs(t3.rect.size.width - 18.0) < 0.05);

    kui::reset_theme();
    kui_ui::set_test_clock(false);
}

// Light EN + Dark ZH (via both ui.chinese and kui::ui_language()) + narrow mobile viewport layout.
fn test_demo_light_en_dark_zh_and_narrow_mobile_layout() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::init(ui);
    kui_ui::set_test_clock(true, 2.0);

    // 1. Light EN desktop (760x520)
    render_demo(ui, dl, 760.0, 520.0);
    assert(kui_ui::drawlist_has_text(dl, "Weekly digest"));
    let eid = kui_ui::eid_hash("digest");
    let box_en = ui.bounds_of(eid);
    // Centered in 520px viewport with pb(34.0) -> (520 - (44 + 34)) / 2 = 221.0
    assert(abs(box_en.size.height - 44.0) < 0.1 && abs(box_en.origin.y - 221.0) < 0.1);
    let light_p = kui::paint_get();
    let track_l, ok_tl = find_track_quad(dl, box_en);
    let thumb_l, ok_thl = find_thumb_quad(dl, box_en);
    assert(ok_tl && ok_thl);
    assert(kui_ui::hsla_eq(track_l.fill, light_p.bright));
    assert(kui_ui::hsla_eq(thumb_l.fill, light_p.inverse));
    assert(abs(thumb_l.rect.origin.x - (track_l.rect.origin.x + 21.0)) < 0.1);

    // 2. Dark ZH via ui.chinese = true
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    ui.chinese = true;
    render_demo(ui, dl, 760.0, 520.0);
    assert(kui_ui::drawlist_has_text(dl, "每周摘要") && !kui_ui::drawlist_has_text(dl, "Weekly digest"));
    let dark_p = kui::paint_get();
    let box_zh = ui.bounds_of(eid);
    let track_d, ok_td = find_track_quad(dl, box_zh);
    let thumb_d, ok_thd = find_thumb_quad(dl, box_zh);
    assert(ok_td && ok_thd);
    assert(kui_ui::hsla_eq(track_d.fill, dark_p.bright));
    assert(kui_ui::hsla_eq(thumb_d.fill, dark_p.inverse));
    assert(dl.texts.len >= 1 && kui_ui::hsla_eq(dl.texts[0].color, dark_p.ink));

    // 3. ZH via kui::set_ui_language(UiLanguage.Chinese) even when ui.chinese == false
    ui.chinese = false;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    render_demo(ui, dl, 760.0, 520.0);
    assert(kui_ui::drawlist_has_text(dl, "每周摘要") && !kui_ui::drawlist_has_text(dl, "Weekly digest"));

    // 4. Narrow mobile layout (320x568) in both ZH and EN
    render_demo(ui, dl, 320.0, 568.0);
    let mob_zh = ui.bounds_of(eid);
    assert(mob_zh.origin.x >= 0.0 && mob_zh.origin.x + mob_zh.size.width <= 320.0);
    assert(abs(mob_zh.size.height - 44.0) < 0.1);
    let mob_track, ok_mt = find_track_quad(dl, mob_zh);
    assert(ok_mt && abs(mob_track.rect.size.width - 42.0) < 0.1 && abs(mob_track.rect.size.height - 24.0) < 0.1);
    assert(dl.texts.len >= 1 && abs(dl.texts[0].x - (mob_track.rect.origin.x + 54.0)) < 0.1);

    kui::set_ui_language(kui::UiLanguage.English);
    render_demo(ui, dl, 320.0, 568.0);
    let mob_en = ui.bounds_of(eid);
    assert(mob_en.origin.x >= 0.0 && mob_en.origin.x + mob_en.size.width <= 320.0);
    assert(kui_ui::drawlist_has_text(dl, "Weekly digest"));

    // Clicking demo switch on mobile toggles checked state and persists across frames
    assert(kui_ui::click_eid(ui, eid));
    render_demo(ui, dl, 320.0, 568.0);
    let ni = kui_ui::find_node_by_id(ui, "digest");
    assert(ni >= 0 && !ui.nodes[ni].style.checked);
    render_demo(ui, dl, 320.0, 568.0);
    let ni2 = kui_ui::find_node_by_id(ui, "digest");
    assert(ni2 >= 0 && !ui.nodes[ni2].style.checked);

    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(false);
}
