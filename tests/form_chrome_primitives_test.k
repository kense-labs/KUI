// Comprehensive 1:1 parity tests for upgraded KUI primitives:
//   - registry/primitives/flyout.k (place_flyout, place_flyout_with_side, place_anchor_box)
//   - registry/primitives/form_chrome.k (form_section/button/glyph/field/panel/hint, calendar_mark,
//     check_stroke, FormReveal sample/popup/wrap/over_trigger/range_progress, RollingValue)
//   - registry/primitives/disclosure.k (0.32s/0.16s timing, 0.002 cutoff, Confirmed event,
//     modal Dialog focus trap & scrim/Escape/Close/Confirm, non-modal Popover auto-flip & outside-click)

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;

fn click_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, clicks: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, clicks: 1, .. }, "");
}

fn test_form_chrome_layout_and_controls() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    let btn_id = kui_ui::eid_hash("fc-btn");
    let gly_id = kui_ui::eid_hash("fc-glyph");
    let fld_id = kui_ui::eid_hash("fc-field");
    let pnl_id = kui_ui::eid_hash("fc-panel");
    let sec_id = kui_ui::eid_hash("fc-section");
    let hint_id = kui_ui::eid_hash("fc-hint");

    var clicked = false;
    fn render_chrome(u: kui_ui::Ui&) -> kui_ui::El {
        if u.was_clicked(btn_id) { clicked = true; }
        let sec = kui::form_section(u, 420.0)
            .id_u64(sec_id)
            .child(kui::form_section_title(u, "Schedule"))
            .child(
                kui::form_panel(u)
                    .id_u64(pnl_id)
                    .child(
                        kui::form_row(u)
                            .child(kui::form_button(u, btn_id, "Apply"))
                            .child(kui::form_glyph(u, gly_id, "Next", kui::Glyph.Arrow))
                    )
                    .child(
                        kui::form_field(u, fld_id, "Date")
                            .child(kui_ui::text_el(u, "2026-11-05"))
                            .child(kui::calendar_mark(u, kui::paint_get().secondary))
                    )
            )
            .child(kui::form_hint(u, "Choose a date").id_u64(hint_id));
        kui_ui::div(u).size_full().flex_col().items_start().p(16.0).child(sec)
    }

    // Wide viewport: section is 420px, button is 32px, glyph is 32x32, field is 44px
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_chrome);
    assert(abs(ui.bounds_of(sec_id).size.width - 420.0) < 0.5);
    assert(abs(ui.bounds_of(btn_id).size.height - 32.0) < 0.5);
    assert(abs(ui.bounds_of(gly_id).size.width - 32.0) < 0.5);
    assert(abs(ui.bounds_of(gly_id).size.height - 32.0) < 0.5);
    assert(abs(ui.bounds_of(fld_id).size.height - 44.0) < 0.5);
    let pnl_node = kui_ui::find_node_by_id(ui, "fc-panel");
    assert(pnl_node >= 0);
    assert(abs(ui.nodes[pnl_node].style.padding.left - 8.0) < 0.1);
    assert(abs(ui.nodes[pnl_node].style.gap_y - 8.0) < 0.1);
    let hint_node = kui_ui::find_node_by_id(ui, "fc-hint");
    assert(hint_node >= 0 && abs(ui.nodes[hint_node].style.line_height - 17.0) < 0.1);

    // Click form_button
    assert(kui_ui::click_eid(ui, btn_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_chrome);
    assert(clicked);

    // Hover form_field -> border shifts to p.faint
    let p = kui::paint_get();
    let fld_n0 = kui_ui::find_node_by_id(ui, "fc-field");
    assert(fld_n0 >= 0 && kui_ui::hsla_eq(ui.nodes[fld_n0].style.border_color, p.line));
    assert(kui_ui::hover_eid(ui, fld_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_chrome);
    let fld_n1 = kui_ui::find_node_by_id(ui, "fc-field");
    assert(fld_n1 >= 0 && kui_ui::hsla_eq(ui.nodes[fld_n1].style.border_color, p.faint));

    // Narrow viewport: form_section clamps to viewport width
    kui_ui::step_frame(ui, dl, 300.0, 420.0, render_chrome);
    assert(ui.bounds_of(sec_id).size.width <= 300.5);
}

fn test_calendar_mark_and_check_stroke() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    // 1. calendar_mark emits a 16x16 stroked outline covering frame + top rings
    ui.begin_frame(100.0, 100.0, 1.0);
    let cal = kui::calendar_mark(ui, kgpui::black());
    kui_ui::finish_frame(ui, dl, cal.idx);
    assert(dl.vertices.len > 24);
    var min_x: f32 = 999.0;
    var max_x: f32 = -999.0;
    var min_y: f32 = 999.0;
    var max_y: f32 = -999.0;
    var vi: i64 = 0;
    while vi < dl.vertices.len {
        let vx = dl.vertices[vi].x;
        let vy = dl.vertices[vi].y;
        if vx < min_x { min_x = vx; }
        if vx > max_x { max_x = vx; }
        if vy < min_y { min_y = vy; }
        if vy > max_y { max_y = vy; }
        vi += 1;
    }
    assert(min_x < 2.5 && max_x > 13.5);
    assert(min_y < 2.5 && max_y > 13.5);

    // 2. check_stroke amount = 0 -> empty canvas (0 vertices)
    ui.begin_frame(100.0, 100.0, 1.0);
    let chk0 = kui::check_stroke(ui, 0.0, 0.0, 20.0, kgpui::black());
    kui_ui::finish_frame(ui, dl, chk0.idx);
    assert(dl.vertices.len == 0);

    // 3. check_stroke phase 1 (amount = 0.35, mixed = 0): only traces first leg up to x ~ 0.42 * 20 = 8.4
    ui.begin_frame(100.0, 100.0, 1.0);
    let chk1 = kui::check_stroke(ui, 0.35, 0.0, 20.0, kgpui::black());
    kui_ui::finish_frame(ui, dl, chk1.idx);
    assert(dl.vertices.len > 6);
    var leg1_max_x: f32 = -999.0;
    var leg1_max_y: f32 = -999.0;
    vi = 0;
    while vi < dl.vertices.len {
        if dl.vertices[vi].x > leg1_max_x { leg1_max_x = dl.vertices[vi].x; }
        if dl.vertices[vi].y > leg1_max_y { leg1_max_y = dl.vertices[vi].y; }
        vi += 1;
    }
    // Never reaches second leg tip at 0.87 * 20 = 17.4
    assert(leg1_max_x < 11.0);
    // Reaches bottom vertex around 0.77 * 20 = 15.4
    assert(leg1_max_y > 14.5);

    // 4. check_stroke full check (amount = 1.0, mixed = 0.0): reaches upper-right tip (0.87*20=17.4, 0.24*20=4.8)
    ui.begin_frame(100.0, 100.0, 1.0);
    let chk_full = kui::check_stroke(ui, 1.0, 0.0, 20.0, kgpui::black());
    kui_ui::finish_frame(ui, dl, chk_full.idx);
    var full_max_x: f32 = -999.0;
    var full_min_y: f32 = 999.0;
    vi = 0;
    while vi < dl.vertices.len {
        if dl.vertices[vi].x > full_max_x { full_max_x = dl.vertices[vi].x; }
        if dl.vertices[vi].y < full_min_y { full_min_y = dl.vertices[vi].y; }
        vi += 1;
    }
    assert(full_max_x > 16.5);
    assert(full_min_y < 5.5);

    // 5. check_stroke mixed dash (amount = 1.0, mixed = 1.0): horizontal dash around y = 0.5 * 20 = 10.0
    ui.begin_frame(100.0, 100.0, 1.0);
    let chk_mix = kui::check_stroke(ui, 1.0, 1.0, 20.0, kgpui::black());
    kui_ui::finish_frame(ui, dl, chk_mix.idx);
    assert(dl.vertices.len > 6);
    var mix_min_y: f32 = 999.0;
    var mix_max_y: f32 = -999.0;
    vi = 0;
    while vi < dl.vertices.len {
        if dl.vertices[vi].y < mix_min_y { mix_min_y = dl.vertices[vi].y; }
        if dl.vertices[vi].y > mix_max_y { mix_max_y = dl.vertices[vi].y; }
        vi += 1;
    }
    assert(mix_min_y > 8.5 && mix_max_y < 11.5);
}

fn test_place_flyout_with_side_and_anchor_box() {
    // 1. Fits below -> stays Bottom
    let top_anchor = kui_ui::bounds(60.0, 40.0, 120.0, 34.0);
    let p1, s1 = kui::place_flyout_with_side(top_anchor, 200.0, 140.0, 720.0, 420.0, kui::FlyoutSide.Bottom, kui::FlyoutAlign.Start, 6.0, 10.0);
    assert(s1 == kui::FlyoutSide.Bottom);
    assert(abs(p1.x - 60.0) < 0.1);
    assert(abs(p1.y - 80.0) < 0.1);

    // Legacy place_flyout matches position
    let p1_legacy = kui::place_flyout(top_anchor, 200.0, 140.0, 720.0, 420.0, kui::FlyoutSide.Bottom, kui::FlyoutAlign.Start, 6.0, 10.0);
    assert(abs(p1_legacy.x - p1.x) < 0.1 && abs(p1_legacy.y - p1.y) < 0.1);

    // 2. Near bottom -> flips to Top
    let bot_anchor = kui_ui::bounds(60.0, 340.0, 120.0, 34.0);
    let p2, s2 = kui::place_flyout_with_side(bot_anchor, 200.0, 140.0, 720.0, 420.0, kui::FlyoutSide.Bottom, kui::FlyoutAlign.Start, 6.0, 10.0);
    assert(s2 == kui::FlyoutSide.Top);
    assert(abs(p2.y - (340.0 - 6.0 - 140.0)) < 0.1);

    // 3. Preferred Top near top edge -> flips to Bottom
    let p3, s3 = kui::place_flyout_with_side(top_anchor, 200.0, 140.0, 720.0, 420.0, kui::FlyoutSide.Top, kui::FlyoutAlign.Start, 6.0, 10.0);
    assert(s3 == kui::FlyoutSide.Bottom);
    assert(abs(p3.y - 80.0) < 0.1);

    // 4. Right near right edge -> flips Left; horizontal clamping
    let right_anchor = kui_ui::bounds(600.0, 100.0, 100.0, 34.0);
    let p4, s4 = kui::place_flyout_with_side(right_anchor, 180.0, 80.0, 720.0, 420.0, kui::FlyoutSide.Right, kui::FlyoutAlign.Start, 6.0, 10.0);
    assert(s4 == kui::FlyoutSide.Left);
    assert(abs(p4.x - (600.0 - 6.0 - 180.0)) < 0.1);

    // Clamping near right viewport boundary when aligned Start on Bottom
    let p5, s5 = kui::place_flyout_with_side(right_anchor, 256.0, 100.0, 720.0, 420.0, kui::FlyoutSide.Bottom, kui::FlyoutAlign.Start, 6.0, 10.0);
    assert(s5 == kui::FlyoutSide.Bottom);
    assert(p5.x + 256.0 <= 720.0 - 10.0 + 0.1);

    // 5. place_anchor_box matches Rust TriggerBounds::place
    let ab1, above1 = kui::place_anchor_box(top_anchor, 720.0, 420.0, 140.0, 6.0, 10.0);
    assert(!above1);
    assert(abs(ab1.x - 60.0) < 0.1 && abs(ab1.y - 80.0) < 0.1);

    let ab2, above2 = kui::place_anchor_box(bot_anchor, 720.0, 420.0, 140.0, 6.0, 10.0);
    assert(above2);
    assert(abs(ab2.x - 60.0) < 0.1 && abs(ab2.y - 334.0) < 0.1);
}

fn test_form_reveal_sample_popup_flip_and_occlusion() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);

    var rev = kui::form_reveal_new(false, kui_ui::eid_hash("rev-pop"));
    let opt_id = kui_ui::eid_hash("rev-opt-1");
    var opt_clicks: i64 = 0;
    var is_open = false;
    var anchor_y: f32 = 40.0;

    fn render_pop(u: kui_ui::Ui&) -> kui_ui::El {
        rev.at(kui_ui::bounds(60.0, anchor_y, 200.0, 44.0));
        let t = rev.sample(u, is_open, 0.26, 0.12);
        if u.was_clicked(opt_id) { opt_clicks += 1; }
        var root = kui_ui::div(u).size_full();
        if is_open || t > 0.0 {
            let menu = kui::form_panel(u)
                .child(kui::form_button(u, opt_id, "Option A").w_full())
                .child(kui_ui::div(u).h(80.0));
            root = root.child(kui::form_reveal_popup(rev, u, menu, t, is_open, 200.0, 140.0, 8.0));
        }
        root
    }

    // Closed initially -> sample returns 0
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_pop);
    assert(rev.alpha == 0.0);

    // Open with anchor near top -> opens BELOW, alpha climbs over 0.16s
    is_open = true;
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_pop);
    kui_ui::advance_test_clock(0.20);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_pop);
    assert(rev.alpha > 0.99);
    assert(!rev.last_above);
    let pb_below = ui.bounds_of(rev.panel_id);
    assert(pb_below.origin.y >= 84.0);
    assert(rev.contains(kui_ui::center(pb_below)));

    // Option click works while open
    let opt_c = kui_ui::center(ui.bounds_of(opt_id));
    click_at(ui, opt_c.x, opt_c.y);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_pop);
    assert(opt_clicks == 1);

    // Begin closing: at +0.05s (mid 0.12s fade), popup is still mounted but OCCLUDED!
    is_open = false;
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_pop);
    kui_ui::advance_test_clock(0.05);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_pop);
    assert(rev.alpha > 0.05 && rev.alpha < 0.95);
    // Click at the exact same option coordinate while closing -> must be occluded!
    click_at(ui, opt_c.x, opt_c.y);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_pop);
    assert(opt_clicks == 1);

    // Advance past 0.12s close fade -> alpha hits 0 and sample returns exact 0.0
    kui_ui::advance_test_clock(0.10);
    let t_done = rev.sample(ui, false, 0.26, 0.12);
    assert(rev.alpha <= 0.001 && t_done == 0.0);

    // Reopen near bottom -> auto-flips ABOVE
    anchor_y = 350.0;
    is_open = true;
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_pop);
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_pop);
    assert(rev.last_above);
    let pb_above = ui.bounds_of(rev.panel_id);
    assert(pb_above.bottom() <= 350.0);
    assert(pb_above.origin.y >= 7.5);

    // Reduced motion snaps immediately
    ui.reduced_motion = true;
    let t_rm_off = rev.sample(ui, false, 0.26, 0.12);
    assert(t_rm_off == 0.0 && rev.alpha == 0.0);
    let t_rm_on = rev.sample(ui, true, 0.26, 0.12);
    assert(t_rm_on == 1.0 && rev.alpha == 1.0);
    kui_ui::set_test_clock(false, 0.0);
}

fn test_form_reveal_wrap_and_over_trigger() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 10.0);

    // 1. form_reveal_wrap measures unclipped inner height and occludes clicks during exit
    var wrap_rev = kui::form_reveal_new(true, kui_ui::eid_hash("rev-wrap"));
    let wrap_btn = kui_ui::eid_hash("rev-wrap-btn");
    let wrap_box = kui_ui::eid_hash("rev-wrap-box");
    var wrap_clicks: i64 = 0;
    var wrap_open = true;
    var wrap_t: f32 = 1.0;

    fn render_wrap(u: kui_ui::Ui&) -> kui_ui::El {
        if u.was_clicked(wrap_btn) { wrap_clicks += 1; }
        let body = kui_ui::div(u).w(240.0).h(180.0).flex_col().p(8.0)
            .child(kui::form_button(u, wrap_btn, "Inside wrap"));
        let w = kui::form_reveal_wrap(wrap_rev, u, body, wrap_t, wrap_open, 100.0, 8.0).id_u64(wrap_box);
        kui_ui::div(u).size_full().flex_col().items_start().p(20.0).child(w)
    }

    // Frame 1 at t=1.0 measures inner child = 180px
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_wrap);
    assert(abs(ui.bounds_of(wrap_rev.inner_id).size.height - 180.0) < 0.5);

    // Frame 2 at t=0.5 closing: outer height scales to measured 180 * 0.5 = 90px, while inner remains 180px!
    wrap_open = false;
    wrap_t = 0.5;
    wrap_rev.alpha = 0.6;
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_wrap);
    assert(abs(ui.bounds_of(wrap_box).size.height - 90.0) < 1.0);
    assert(abs(ui.bounds_of(wrap_rev.inner_id).size.height - 180.0) < 0.5);

    // Click inside closing wrap -> occluded!
    let wb_c = kui_ui::center(ui.bounds_of(wrap_btn));
    click_at(ui, wb_c.x, wb_c.y);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_wrap);
    assert(wrap_clicks == 0);

    // 2. range_progress + form_reveal_over_trigger (delayed open fade, fast close fade, expanding surface)
    var rng = kui::form_reveal_new(false, kui_ui::eid_hash("rev-range"));
    rng.at(kui_ui::bounds(40.0, 50.0, 220.0, 44.0));
    var rng_open = true;

    // On open at t=0s and +0.05s (< 0.07s delay): alpha stays 0 while spring already moves!
    let rp0 = rng.range_progress(ui, true);
    assert(rp0 == 0.0 && rng.alpha == 0.0);
    kui_ui::advance_test_clock(0.05);
    let rp_delay = rng.range_progress(ui, true);
    assert(rp_delay > 0.01 && rng.alpha == 0.0);

    // At +0.20s (past 0.07s delay): both alpha and spring progress smoothly
    kui_ui::advance_test_clock(0.15);
    let rp_mid = rng.range_progress(ui, true);
    assert(rp_mid > rp_delay && rng.alpha > 0.3);

    // Settle open
    kui_ui::advance_test_clock(0.80);
    let rp_full = rng.range_progress(ui, true);
    assert(rp_full > 0.99 && rng.alpha > 0.99);

    fn render_range(u: kui_ui::Ui&) -> kui_ui::El {
        let t = rng.range_progress(u, rng_open);
        let content = kui_ui::div(u).w_full().h(260.0).child(kui_ui::text_el(u, "Nov 2026"));
        let moving = kui_ui::text_el(u, "Range").absolute().left(12.0).top(12.0);
        kui_ui::div(u).size_full().child(
            kui::form_reveal_over_trigger(rng, u, content, t, rng_open, 520.0, moving.idx)
        )
    }

    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_range);
    // Second frame picks up measured height 260 + 2 = 262px
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_range);
    let rng_b = ui.bounds_of(rng.panel_id);
    assert(abs(rng_b.size.width - 520.0) < 1.5);
    assert(abs(rng_b.size.height - 262.0) < 2.0);

    // Close: at +0.13s, content alpha is 0 (0.12s fade) while backing surface spring (0.38s) is still alive!
    rng_open = false;
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_range);
    kui_ui::advance_test_clock(0.13);
    let rp_closing = rng.range_progress(ui, false);
    assert(rng.alpha <= 0.001 && rp_closing > 0.15);

    kui_ui::set_test_clock(false, 0.0);
}

fn test_rolling_value_per_char_diff_and_steady_shared_chars() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 5.0);

    var rv = kui::rolling_value_new();

    // Initial render: stationary single label "128"
    ui.begin_frame(300.0, 80.0, 1.0);
    let r0 = rv.rolling_value_label(ui, "128", 1.0);
    kui_ui::finish_frame(ui, dl, r0.idx);
    assert(kui_ui::drawlist_has_text(dl, "128"));
    assert(ui.nodes[r0.idx].child_count == 1);

    // Change "128" -> "129" with direction = +1.0, advance 0.06s
    ui.begin_frame(300.0, 80.0, 1.0);
    let _ = rv.rolling_value_label(ui, "129", 1.0);
    kui_ui::advance_test_clock(0.06);
    ui.begin_frame(300.0, 80.0, 1.0);
    let r1 = rv.rolling_value_label(ui, "129", 1.0);
    kui_ui::finish_frame(ui, dl, r1.idx);

    // Row has 3 character slots: '1' (steady), '2' (steady), '8'->'9' (2 moving copies)
    assert(ui.nodes[r1.idx].child_count == 3);
    let c0 = ui.nodes[r1.idx].first_child;
    let c1 = ui.nodes[c0].next_sibling;
    let c2 = ui.nodes[c1].next_sibling;
    assert(ui.nodes[c0].child_count == 1);
    assert(ui.nodes[c1].child_count == 1);
    assert(ui.nodes[c2].child_count == 2);
    // Outgoing '8' moves UP (top < 0), incoming '9' enters from DOWN (top > 0)
    let out_node = ui.nodes[c2].first_child;
    let in_node = ui.nodes[out_node].next_sibling;
    assert(ui.nodes[out_node].style.inset_top < -0.5);
    assert(ui.nodes[out_node].style.opacity > 0.0 && ui.nodes[out_node].style.opacity < 1.0);
    assert(ui.nodes[in_node].style.inset_top > 0.5);
    assert(ui.nodes[in_node].style.opacity > 0.0 && ui.nodes[in_node].style.opacity < 1.0);

    // Advance past 0.24s -> settles back to single label "129"
    kui_ui::advance_test_clock(0.25);
    ui.begin_frame(300.0, 80.0, 1.0);
    let r2 = rv.rolling_value_label(ui, "129", 1.0);
    kui_ui::finish_frame(ui, dl, r2.idx);
    assert(ui.nodes[r2.idx].child_count == 1);
    assert(kui_ui::drawlist_has_text(dl, "129"));

    // Reverse direction (-1.0): "129" -> "120" -> outgoing '9' moves DOWN (top > 0), incoming '0' from UP (top < 0)
    ui.begin_frame(300.0, 80.0, 1.0);
    let _ = rv.rolling_value_label(ui, "120", -1.0);
    kui_ui::advance_test_clock(0.06);
    ui.begin_frame(300.0, 80.0, 1.0);
    let r3 = rv.rolling_value_label(ui, "120", -1.0);
    kui_ui::finish_frame(ui, dl, r3.idx);
    let rc0 = ui.nodes[r3.idx].first_child;
    let rc1 = ui.nodes[rc0].next_sibling;
    let rc2 = ui.nodes[rc1].next_sibling;
    let out3 = ui.nodes[rc2].first_child;
    let in3 = ui.nodes[out3].next_sibling;
    assert(ui.nodes[out3].style.inset_top > 0.5);
    assert(ui.nodes[in3].style.inset_top < -0.5);

    // Reduced motion settles immediately
    ui.reduced_motion = true;
    ui.begin_frame(300.0, 80.0, 1.0);
    let r4 = rv.rolling_value_label(ui, "121", 1.0);
    kui_ui::finish_frame(ui, dl, r4.idx);
    assert(ui.nodes[r4.idx].child_count == 1);
    assert(kui_ui::drawlist_has_text(dl, "121"));

    kui_ui::set_test_clock(false, 0.0);
}

fn test_disclosure_surface_timing_modal_focus_trap_and_events() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 20.0);

    // 1. Standalone DisclosureSurface timing (0.32s open / 0.16s close, 0.002 visibility cutoff)
    var s0 = kui::disclosure_new(false);
    assert(!s0.is_visible(false));
    assert(s0.set_open(true, false) == kui::SurfaceEvent.Opened);
    assert(s0.set_open(true, false) == kui::SurfaceEvent.None);
    kui_ui::advance_test_clock(0.10);
    let f_mid, act_mid = s0.factor(false);
    assert(f_mid > 0.15 && f_mid < 0.90 && act_mid);
    kui_ui::advance_test_clock(0.70);
    let f_open, _ = s0.factor(false);
    assert(f_open > 0.99);

    assert(s0.toggle_open(false) == kui::SurfaceEvent.Closed);
    kui_ui::advance_test_clock(0.05);
    let f_closing, _ = s0.factor(false);
    assert(f_closing > 0.05 && s0.is_visible(false));
    kui_ui::advance_test_clock(0.60);
    let f_gone, _ = s0.factor(false);
    assert(f_gone < 0.002 && !s0.is_visible(false));

    // 2. Full modal Dialog via disclosure_surface_render (with external buttons before/after to test focus trap!)
    var dlg = kui::disclosure_new(false);
    var last_ev = kui::SurfaceEvent.None;
    let body_btn_id = kui_ui::eid_hash("dlg-body-btn");
    let ext_before_id = kui_ui::eid_hash("ext-before");
    let ext_after_id = kui_ui::eid_hash("ext-after");

    let trig_id = kui::disclosure_trigger_id("review");
    let panel_id = kui::disclosure_panel_id("review");
    let dismiss_id = kui::disclosure_dismiss_id("review");
    let cancel_id = kui::disclosure_cancel_id("review");
    let accept_id = kui::disclosure_accept_id("review");
    let backdrop_id = kui::disclosure_backdrop_id("review");

    fn render_modal(u: kui_ui::Ui&) -> kui_ui::El {
        let body = kui_ui::div(u).flex_col().gap(8.0)
            .child(kui_ui::text_el(u, "Three files are ready to publish."))
            .child(kui::form_button(u, body_btn_id, "Inspect diff"));
        let cfg = kui::disclosure_config("review", "Review changes", "Publish workspace", true)
            .with_description("Your team will see these changes immediately.")
            .with_body(body)
            .with_cancel("Keep editing")
            .with_confirm("Publish now");
        let surf, ev = kui::disclosure_surface_render(dlg, u, cfg);
        last_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_center().justify_center().gap(12.0)
            .child(kui::form_button(u, ext_before_id, "Before"))
            .child(surf)
            .child(kui::form_button(u, ext_after_id, "After"))
    }

    // Initial closed frame
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(!dlg.open);
    assert(!kui_ui::drawlist_has_text(dl, "Publish workspace"));

    // Click trigger -> opens, emits Opened, moves focus to dismiss_id (Close button)
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(dlg.open && last_ev == kui::SurfaceEvent.Opened);
    assert(ui.is_focused(dismiss_id));

    // Settle animation -> check 440px max width, 32x32 Close button, full-viewport backdrop
    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(kui_ui::drawlist_has_text(dl, "Publish workspace"));
    assert(abs(ui.bounds_of(panel_id).size.width - 440.0) < 1.0);
    assert(abs(ui.bounds_of(dismiss_id).size.width - 32.0) < 0.5);
    assert(abs(ui.bounds_of(dismiss_id).size.height - 32.0) < 0.5);
    assert(abs(ui.bounds_of(backdrop_id).size.width - 720.0) < 0.5);
    assert(abs(ui.bounds_of(backdrop_id).size.height - 420.0) < 0.5);

    // Tab trap forward: dismiss -> body_btn -> cancel -> accept -> wraps back to dismiss!
    kui_ui::press_key(ui, "Tab", false);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(ui.is_focused(body_btn_id));

    kui_ui::press_key(ui, "Tab", false);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(ui.is_focused(cancel_id));

    kui_ui::press_key(ui, "Tab", false);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(ui.is_focused(accept_id));

    kui_ui::press_key(ui, "Tab", false);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(ui.is_focused(dismiss_id));

    // Shift+Tab from dismiss wraps backward to accept!
    kui_ui::press_key(ui, "Tab", true);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(ui.is_focused(accept_id));

    // Escape closes & restores focus to trigger
    kui_ui::press_key(ui, "Escape");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(!dlg.open && last_ev == kui::SurfaceEvent.Closed);
    assert(ui.is_focused(trig_id));

    // Settle close, reopen, click backdrop corner (5, 5) -> closes & restores focus to trigger
    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(dlg.open);
    click_at(ui, 5.0, 5.0);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(!dlg.open && last_ev == kui::SurfaceEvent.Closed);
    assert(ui.is_focused(trig_id));

    // Reopen + click Confirm -> emits SurfaceEvent.Confirmed & restores focus to trigger
    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(kui_ui::click_eid(ui, accept_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(!dlg.open && last_ev == kui::SurfaceEvent.Confirmed);
    assert(ui.is_focused(trig_id));

    // Chinese locale translates Close button aria-label
    ui.chinese = true;
    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_modal);
    assert(kui_ui::find_node_by_aria_label(ui, "关闭") >= 0);

    kui_ui::set_test_clock(false, 0.0);
}

fn test_disclosure_surface_popover_flip_focus_and_outside_click() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 40.0);

    var pop = kui::disclosure_new(false);
    var last_ev = kui::SurfaceEvent.None;
    var top_pad: f32 = 24.0;

    let trig_id = kui::disclosure_trigger_id("checks");
    let panel_id = kui::disclosure_panel_id("checks");
    let cancel_id = kui::disclosure_cancel_id("checks");
    let accept_id = kui::disclosure_accept_id("checks");

    fn render_popover(u: kui_ui::Ui&) -> kui_ui::El {
        let cfg = kui::disclosure_config("checks", "Why this status?", "Ready for review", false)
            .with_icon(kui::Glyph.HelpCircle)
            .with_description("All required checks passed.")
            .with_cancel("Got it")
            .with_confirm("Approve");
        let surf, ev = kui::disclosure_surface_render(pop, u, cfg);
        last_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_start().pl(40.0).pt(top_pad).child(surf)
    }

    // 1. Trigger near top -> opens BELOW, width 256px, 36px flex_1 buttons, focus moves to panel_id
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_popover);
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_popover);
    assert(pop.open && last_ev == kui::SurfaceEvent.Opened);
    assert(ui.is_focused(panel_id));

    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_popover);
    assert(!pop.last_above);
    let tb1 = ui.bounds_of(trig_id);
    let pb1 = ui.bounds_of(panel_id);
    assert(abs(pb1.size.width - 256.0) < 1.0);
    assert(pb1.origin.y >= tb1.bottom() + 5.0);
    assert(abs(ui.bounds_of(cancel_id).size.height - 36.0) < 0.5);
    assert(abs(ui.bounds_of(accept_id).size.height - 36.0) < 0.5);

    // 2. Click inside panel (non-button header area) keeps popover open
    click_at(ui, pb1.origin.x + 12.0, pb1.origin.y + 12.0);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_popover);
    assert(pop.open);

    // 3. Click outside both trigger & panel dismisses popover & restores focus to trigger
    click_at(ui, 650.0, 350.0);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_popover);
    assert(!pop.open && last_ev == kui::SurfaceEvent.Closed);
    assert(ui.is_focused(trig_id));

    // 4. Move trigger near bottom of viewport -> auto-flips ABOVE with 10px margin
    kui_ui::advance_test_clock(0.60);
    top_pad = 350.0;
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_popover);
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_popover);
    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_popover);
    assert(pop.open && pop.last_above);
    let tb2 = ui.bounds_of(trig_id);
    let pb2 = ui.bounds_of(panel_id);
    assert(pb2.bottom() <= tb2.origin.y - 5.0);
    assert(pb2.origin.y >= 9.5);

    // 5. Confirm button on popover emits SurfaceEvent.Confirmed & restores focus to trigger
    assert(kui_ui::click_eid(ui, accept_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_popover);
    assert(!pop.open && last_ev == kui::SurfaceEvent.Confirmed);
    assert(ui.is_focused(trig_id));

    kui_ui::set_test_clock(false, 0.0);
}
