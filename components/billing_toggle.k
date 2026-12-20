// BillingToggle — A two-period pricing control with stable, keyboard-accessible selection,
// measured-bounds sliding pill with shadow washes/specular line, and morphing savings badge.
// Source-to-source pure-K port of KUI registry/src/components/billing_toggle.rs & extra_story/inputs.rs.

namespace kui_billing_toggle;

import std;
import math;
import dictionary;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.draw;
import engine.path;
import engine.style;
import engine.state;
import engine.element;
import engine.text;
import foundation.tokens;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;

enum BillingPeriod {
    Monthly,
    Annual,
}

struct BillingChanged {
    period: BillingPeriod,
}

struct BillingToggle {
    id_str: const u8[:],
    period: BillingPeriod = BillingPeriod.Annual,
    discount_label: const u8[:] = "Save 20%",
    active_savings: const u8[:] = "",
    monthly_label: const u8[:] = "",
    yearly_label: const u8[:] = "",
    label_str: const u8[:] = "",
    hide_label: bool = true,
    inline_badge: bool = false,
    is_disabled: bool = false,
    slide: kui_ui::Slide = kui_ui::Slide {},
    badge_dirty: bool = false,
}

struct HighlightState {
    initialized: bool = false,
    target_idx: i64 = -1,
    target_x: f32 = 0.0,
    target_w: f32 = 0.0,
    x: kui_ui::Slide = kui_ui::Slide {},
    w: kui_ui::Slide = kui_ui::Slide {},
    badge_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    last_period: i64 = -1,
}

var g_bt_state: dictionary<u64, HighlightState> = dictionary<u64, HighlightState> {};

// Preserved public contract used by tests/all_components_test.k:
//   var bt = kui_billing_toggle::new("bt1", kui_billing_toggle::BillingPeriod.Annual, "Save 20%");
//   let bt_el, changed = bt.render(ui);
fn new(
    id: const u8[:],
    initial: BillingPeriod = BillingPeriod.Annual,
    discount: const u8[:] = "Save 20%",
) -> BillingToggle {
    let v: f32 = if initial == BillingPeriod.Annual { 1.0 } else { 0.0 };
    BillingToggle {
        id_str: id,
        period: initial,
        discount_label: discount,
        active_savings: "",
        monthly_label: "",
        yearly_label: "",
        label_str: "",
        hide_label: true,
        inline_badge: false,
        is_disabled: false,
        slide: kui_ui::slide_new(v),
        badge_dirty: false,
    }
}

fn with_labels(bt: BillingToggle, monthly: const u8[:], yearly: const u8[:]) -> BillingToggle {
    BillingToggle { monthly_label: monthly, yearly_label: yearly, ..bt }
}

fn with_label(bt: BillingToggle, label: const u8[:]) -> BillingToggle {
    BillingToggle { label_str: label, hide_label: false, ..bt }
}

fn with_hide_label(bt: BillingToggle, hide: bool) -> BillingToggle {
    BillingToggle { hide_label: hide, ..bt }
}

fn with_savings(bt: BillingToggle, badge: const u8[:]) -> BillingToggle {
    BillingToggle { discount_label: badge, ..bt }
}

fn with_active_savings(bt: BillingToggle, badge: const u8[:]) -> BillingToggle {
    BillingToggle { active_savings: badge, ..bt }
}

fn with_period(bt: BillingToggle, period: BillingPeriod) -> BillingToggle {
    let v: f32 = if period == BillingPeriod.Annual { 1.0 } else { 0.0 };
    BillingToggle { period: period, slide: kui_ui::slide_new(v), ..bt }
}

fn with_inline_badge(bt: BillingToggle, inline_b: bool = true) -> BillingToggle {
    BillingToggle { inline_badge: inline_b, ..bt }
}

fn with_disabled(bt: BillingToggle, disabled: bool) -> BillingToggle {
    BillingToggle { is_disabled: disabled, ..bt }
}

fn set_disabled(bt: BillingToggle&, disabled: bool) {
    bt.is_disabled = disabled;
}

fn period(bt: const BillingToggle&) -> BillingPeriod {
    bt.period
}

fn set_period(bt: BillingToggle&, next: BillingPeriod) {
    if bt.period != next {
        bt.period = next;
        bt.badge_dirty = true;
    }
}

// Track actual laid-out bounds: snap on first frame or resize of same index; glide 0.34s on index switch.
fn highlight_rect(
    hs: HighlightState&,
    selected: i64,
    rel_x: f32,
    rel_w: f32,
    rm: bool,
) -> f32, f32, bool {
    if !hs.initialized {
        hs.initialized = true;
        hs.target_idx = selected;
        hs.target_x = rel_x;
        hs.target_w = rel_w;
        hs.x = kui_ui::slide_new(rel_x);
        hs.w = kui_ui::slide_new(rel_w);
        return rel_x, rel_w, false;
    }
    if hs.target_idx != selected {
        hs.target_idx = selected;
        hs.target_x = rel_x;
        hs.target_w = rel_w;
        hs.x.duration(rel_x, 0.34, rm);
        hs.w.duration(rel_w, 0.34, rm);
    } else if abs(hs.target_x - rel_x) > 0.5 || abs(hs.target_w - rel_w) > 0.5 {
        hs.target_x = rel_x;
        hs.target_w = rel_w;
        hs.x.reset(rel_x);
        hs.w.reset(rel_w);
    }
    let xv, xa = hs.x.value(rm);
    let wv, wa = hs.w.value(rm);
    return xv, max(0.0, wv), xa || wa;
}

fn render(bt: BillingToggle&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let p = kui::paint_get();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let full_r = kui::theme_global().tokens.radius.full;
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(bt.id_str);
    let track_id = kui_ui::eid_child(base, "track");
    let m_id = kui_ui::eid_child(base, "monthly");
    let a_id = kui_ui::eid_child(base, "annual");
    let anim_key = kui_ui::eid_index(base, ui.kg_session_id);
    var changed = false;

    if !bt.is_disabled {
        if ui.was_clicked(m_id) && bt.period != BillingPeriod.Monthly {
            bt.period = BillingPeriod.Monthly;
            changed = true;
        }
        if ui.was_clicked(a_id) && bt.period != BillingPeriod.Annual {
            bt.period = BillingPeriod.Annual;
            changed = true;
        }
        // Keyboard navigation (exact billing_toggle.rs:401-410)
        if ui.is_focused(m_id) || ui.is_focused(a_id) {
            if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") || ui.key_pressed_named("Home") {
                if bt.period != BillingPeriod.Monthly {
                    bt.period = BillingPeriod.Monthly;
                    changed = true;
                }
                ui.set_focus(m_id, true);
            } else if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") || ui.key_pressed_named("End") {
                if bt.period != BillingPeriod.Annual {
                    bt.period = BillingPeriod.Annual;
                    changed = true;
                }
                ui.set_focus(a_id, true);
            }
        }
    }

    let is_annual = bt.period == BillingPeriod.Annual;
    let sel_idx: i64 = if is_annual { 1 } else { 0 };
    let monthly_lbl: const u8[:] = if bt.monthly_label.len > 0 {
        bt.monthly_label
    } else {
        kui::tr(ui, "Monthly", "按月")
    };
    let annual_lbl: const u8[:] = if bt.yearly_label.len > 0 {
        bt.yearly_label
    } else {
        kui::tr(ui, "Yearly", "按年")
    };

    let has_badge = bt.discount_label.len > 0;
    let inactive_badge = bt.discount_label;
    let active_badge: const u8[:] = if bt.active_savings.len > 0 { bt.active_savings } else { bt.discount_label };
    let shown_badge = if is_annual { active_badge } else { inactive_badge };
    let prev_badge = if is_annual { inactive_badge } else { active_badge };

    let opt_h: f32 = if bt.inline_badge { 36.0 } else { 34.0 };
    let badge_text_w = max(kui::label_advance(prev_badge, 12.0), kui::label_advance(shown_badge, 12.0));
    let badge_w: f32 = if has_badge { ceil(badge_text_w + 16.0) } else { 0.0 };

    // Estimate option widths for frame-1 fallback; prefer exact laid-out bounds once measured
    let est_mw = ceil(kui::label_advance(monthly_lbl, 14.0) + (if bt.inline_badge { 24.0 } else { 28.0 }));
    let est_aw = ceil(
        kui::label_advance(annual_lbl, 14.0)
            + (if bt.inline_badge && has_badge { 28.0 } else if bt.inline_badge { 24.0 } else if has_badge { 19.0 } else { 28.0 })
            + (if has_badge { (if bt.inline_badge { ceil(badge_text_w) } else { badge_w }) + 8.0 } else { 0.0 }),
    );

    let tb = ui.bounds_of(track_id);
    let mb = ui.bounds_of(m_id);
    let ab = ui.bounds_of(a_id);
    let use_measured = tb.size.width > 10.0 && mb.size.width > 10.0 && ab.size.width > 10.0;
    let target_x: f32 = if use_measured {
        if is_annual { ab.origin.x - tb.origin.x } else { mb.origin.x - tb.origin.x }
    } else {
        if is_annual { 4.0 + est_mw } else { 4.0 }
    };
    let target_w: f32 = if use_measured {
        if is_annual { ab.size.width } else { mb.size.width }
    } else {
        if is_annual { est_aw } else { est_mw }
    };
    let track_w: f32 = if use_measured { tb.size.width } else { est_mw + est_aw + 8.0 };
    let track_h: f32 = opt_h + 8.0;

    let hs .= g_bt_state.get_or_insert(anim_key, HighlightState { .. });
    if hs.last_period < 0 {
        hs.last_period = sel_idx;
        hs.badge_clock = kui_ui::phase_clock_new();
    } else if hs.last_period != sel_idx || changed || bt.badge_dirty {
        hs.last_period = sel_idx;
        hs.badge_clock.restart(rm);
        bt.badge_dirty = false;
    }

    let pill_x, pill_w, pill_anim = highlight_rect(hs, sel_idx, target_x, target_w, rm);
    let badge_age, badge_anim = hs.badge_clock.time(0.24, rm);
    if pill_anim || badge_anim { ui.request_animation_frame(); }

    // Paint sliding pill with Rust shadow washes + 1px border + dark-mode 1px top highlight
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    if pill_w > 0.0 && opt_h > 0.0 {
        let px_y: f32 = 4.0;
        let pr = min(full_r, min(pill_w * 0.5, opt_h * 0.5));
        let black_c = kui_ui::rgb(0x000000);
        if dark {
            pb.reset();
            pb.add_rounded_rect(pill_x - 1.0, px_y, pill_w + 2.0, opt_h + 2.0, pr + 1.0, pr + 1.0);
            pb.fill_into(dl, black_c.opacity(0.30));
        } else {
            pb.reset();
            pb.add_rounded_rect(pill_x - 3.0, px_y - 1.0, pill_w + 6.0, opt_h + 6.0, pr + 3.0, pr + 3.0);
            pb.fill_into(dl, black_c.opacity(0.04));
            pb.reset();
            pb.add_rounded_rect(pill_x - 1.0, px_y, pill_w + 2.0, opt_h + 2.0, pr + 1.0, pr + 1.0);
            pb.fill_into(dl, black_c.opacity(0.06));
        }
        // Main pill fill + 1px border
        pb.reset();
        pb.add_rounded_rect(pill_x, px_y, pill_w, opt_h, pr, pr);
        pb.fill_into(dl, p.panel);
        let pill_border = if dark { p.line } else { p.line.opacity(0.72) };
        pb.stroke_into(dl, 1.0, pill_border, true);
        // Dark-mode 1px top inner specular highlight
        if dark && pill_w > pr * 2.0 {
            pb.reset();
            pb.add_rect(pill_x + pr, px_y + 1.0, max(0.0, pill_w - pr * 2.0), 1.0);
            pb.fill_into(dl, kgpui::white().opacity(0.05));
        }
    }

    let m_hov = !bt.is_disabled && is_annual && ui.is_hovered(m_id);
    let a_hov = !bt.is_disabled && !is_annual && ui.is_hovered(a_id);

    let seg_m = kui_ui::div(ui)
        .id_u64(m_id)
        .role(kgpui::Role.RadioButton)
        .aria_label(monthly_lbl)
        .tab_index(if !is_annual && !bt.is_disabled { 0 } else { -1 })
        .checked(!is_annual)
        .flex_none()
        .h(opt_h)
        .pl(if bt.inline_badge { 12.0 } else { 14.0 })
        .pr(if bt.inline_badge { 12.0 } else { 14.0 })
        .flex_row()
        .items_center()
        .justify_center()
        .rounded(full_r)
        .bg(kgpui::transparent_black())
        .cursor(if !is_annual || bt.is_disabled { kgpui::CursorStyle.Arrow } else { kgpui::CursorStyle.PointingHand })
        .focus_ring(p.focus)
        .child(
            kui_ui::text_el(ui, monthly_lbl)
                .text_size(14.0)
                .line_height(14.0)
                .font_medium()
                .text_color(if !is_annual { p.ink } else if m_hov { p.secondary } else { p.faint })
                .whitespace_nowrap(),
        );

    let aria_a: u8[>..] = if has_badge {
        str(annual_lbl, " · ", shown_badge)
    } else {
        str(annual_lbl)
    };
    var seg_a = kui_ui::div(ui)
        .id_u64(a_id)
        .role(kgpui::Role.RadioButton)
        .aria_label(aria_a)
        .tab_index(if is_annual && !bt.is_disabled { 0 } else { -1 })
        .checked(is_annual)
        .flex_none()
        .h(opt_h)
        .pl(if bt.inline_badge { 12.0 } else { 14.0 })
        .pr(if bt.inline_badge && has_badge { 16.0 } else if bt.inline_badge { 12.0 } else if has_badge { 5.0 } else { 14.0 })
        .flex_row()
        .items_center()
        .justify_center()
        .gap(8.0)
        .rounded(full_r)
        .bg(kgpui::transparent_black())
        .cursor(if is_annual || bt.is_disabled { kgpui::CursorStyle.Arrow } else { kgpui::CursorStyle.PointingHand })
        .focus_ring(p.focus)
        .child(
            kui_ui::text_el(ui, annual_lbl)
                .text_size(14.0)
                .line_height(14.0)
                .font_medium()
                .text_color(if is_annual { p.ink } else if a_hov { p.secondary } else { p.faint })
                .whitespace_nowrap(),
        );

    if has_badge {
        if bt.inline_badge {
            seg_a = seg_a.child(
                kui_ui::text_el(ui, shown_badge)
                    .flex_none()
                    .text_size(12.0)
                    .text_color(p.secondary)
                    .whitespace_nowrap(),
            );
        } else {
            let enter = if rm { 1.0 } else { kui_ui::ease(kui_ui::clamp01(badge_age / 0.24)) };
            let exit = if rm { 1.0 } else { kui_ui::standard_ease(kui_ui::clamp01(badge_age / 0.16)) };
            let tint = if rm { 1.0 } else { kui_ui::standard_ease(kui_ui::clamp01(badge_age / 0.24)) };
            let shown_tint = if is_annual { tint } else { 1.0 - tint };
            let rest_bg = p.ink.opacity(0.06);
            let on_bg = p.success.opacity(if dark { 0.18 } else { 0.13 });
            let on_fg = if dark { p.success } else { p.ink.blend(p.success.opacity(0.88)) };
            let badge_fg = p.secondary.blend(on_fg.opacity(shown_tint));

            var badge_pill = kui_ui::div(ui)
                .flex_none()
                .relative()
                .h(24.0)
                .w(badge_w)
                .px_pad(8.0)
                .rounded(full_r)
                .bg(rest_bg.blend(on_bg.opacity(shown_tint)))
                .overflow_hidden()
                .flex_row()
                .items_center()
                .justify_center()
                .child(
                    kui_ui::text_el(ui, shown_badge)
                        .relative()
                        .top((1.0 - enter) * 5.4)
                        .opacity(enter)
                        .text_size(12.0)
                        .line_height(16.0)
                        .font_medium()
                        .text_color(badge_fg)
                        .whitespace_nowrap(),
                );
            if exit < 1.0 && prev_badge != shown_badge {
                badge_pill = badge_pill.child(
                    kui_ui::text_el(ui, prev_badge)
                        .absolute()
                        .top(-exit * 5.4)
                        .opacity(1.0 - exit)
                        .text_size(12.0)
                        .line_height(16.0)
                        .font_medium()
                        .text_color(badge_fg)
                        .whitespace_nowrap(),
                );
            }
            seg_a = seg_a.child(badge_pill);
        }
    }

    var track = kui_ui::div(ui)
        .id_u64(track_id)
        .relative()
        .flex_none()
        .flex_row()
        .items_center()
        .p(3.0)
        .rounded(full_r)
        .bg(if bt.inline_badge { p.panel.blend(p.ink.opacity(0.05)) } else { p.tray })
        .border_1()
        .border_color(p.line)
        .child(
            kui_ui::canvas_el(ui, track_w, track_h, dl.vertices)
                .absolute()
                .top(0.0)
                .left(0.0),
        )
        .child(seg_m)
        .child(seg_a);
    if bt.is_disabled {
        track = track.opacity(0.45);
    }

    let aria_grp: const u8[:] = if bt.label_str.len > 0 {
        bt.label_str
    } else {
        kui::tr(ui, "Billing period", "计费周期")
    };
    var root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.RadioGroup)
        .aria_label(aria_grp)
        .flex_col()
        .items_start()
        .gap(6.0);
    if !bt.hide_label && bt.label_str.len > 0 {
        root = root.child(
            kui_ui::text_el(ui, bt.label_str)
                .text_size(14.0)
                .line_height(20.0)
                .text_color(p.faint),
        );
    }
    root = root.child(track);

    return root, changed;
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let sid = kui_ui::eid_hash("demo:billing-toggle");

    var is_yearly = false;
    {
        let st .= ui.state_of(sid);
        is_yearly = st.bool_val;
    }

    var bt = new(
        "billing-period",
        if is_yearly { BillingPeriod.Annual } else { BillingPeriod.Monthly },
        kui::tr(ui, "Save 20%", "节省 20%"),
    ).with_labels(kui::tr(ui, "Monthly", "按月"), kui::tr(ui, "Yearly", "按年"));
    let toggle_el, _ = bt.render(ui);
    is_yearly = bt.period == BillingPeriod.Annual;
    {
        let st2 .= ui.state_of(sid);
        st2.bool_val = is_yearly;
    }

    let names: (const u8[:])[3] = [
        kui::tr(ui, "Solo", "个人版"),
        kui::tr(ui, "Team", "团队版"),
        kui::tr(ui, "Company", "企业版"),
    ];
    let descs: (const u8[:])[3] = [
        kui::tr(ui, "One person, every device", "单人使用，覆盖所有设备"),
        kui::tr(ui, "Shared spaces for up to 20", "最多 20 人的共享空间"),
        kui::tr(ui, "SSO, audit log, and admin roles", "单点登录、审计日志与管理员权限"),
    ];
    let mo_prices: i64[3] = [10, 20, 40];
    let yr_prices: i64[3] = [8, 16, 32];
    let billed_yr: i64[3] = [96, 192, 384];

    var rows = kui_ui::div(ui).w_full().flex_col();
    var i: i64 = 0;
    while i < 3 {
        let shown = if is_yearly { yr_prices[i] } else { mo_prices[i] };
        let note_str: u8[>..] = if is_yearly {
            if zh { str("按年计费 $", billed_yr[i]) } else { str("$", billed_yr[i], " billed yearly") }
        } else {
            str(kui::tr(ui, "Billed monthly", "按月计费"))
        };

        var price_row = kui_ui::div(ui).flex_row().gap(5.0);
        ui.nodes[price_row.idx].style.align_items = kui_ui::Align.Baseline;
        if is_yearly {
            let old_s = str("$", mo_prices[i]);
            price_row = price_row.child(
                kui_ui::div(ui)
                    .relative()
                    .flex_none()
                    .child(
                        kui_ui::text_el(ui, old_s)
                            .text_size(13.0)
                            .text_color(p.faint)
                            .whitespace_nowrap(),
                    )
                    .child(
                        kui_ui::div(ui)
                            .absolute()
                            .left(0.0)
                            .right(0.0)
                            .top(8.5)
                            .h(1.0)
                            .bg(p.faint),
                    ),
            );
        }
        price_row = price_row
            .child(kui_ui::text_el(ui, str("$", shown)).text_size(18.0).font_semibold().text_color(p.ink).whitespace_nowrap())
            .child(kui_ui::text_el(ui, kui::tr(ui, "/mo", "/月")).text_size(12.0).text_color(p.faint).whitespace_nowrap());

        var row = kui_ui::div(ui)
            .w_full()
            .py_pad(14.0)
            .px_pad(20.0)
            .flex_row()
            .items_center()
            .justify_between()
            .gap(12.0)
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .flex_col()
                    .gap(2.0)
                    .child(kui_ui::text_el(ui, names[i]).text_size(14.5).font_medium().text_color(p.ink))
                    .child(kui_ui::text_el(ui, descs[i]).text_size(12.5).text_color(p.secondary)),
            )
            .child(
                kui_ui::div(ui)
                    .flex_none()
                    .flex_col()
                    .items_end()
                    .gap(2.0)
                    .child(price_row)
                    .child(kui_ui::text_el(ui, note_str).text_size(11.5).text_color(if is_yearly { p.secondary } else { p.faint }).whitespace_nowrap()),
            );
        if i > 0 { row = row.border_t_1().border_color(p.line); }
        rows = rows.child(row);
        i += 1;
    }

    kui_ui::div(ui)
        .w_full()
        .max_w(520.0)
        .rounded(r)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .overflow_hidden()
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(20.0)
                .py_pad(16.0)
                .border_b_1()
                .border_color(p.line)
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(12.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Plans", "套餐方案")).text_size(16.0).font_semibold().text_color(p.ink).whitespace_nowrap())
                .child(toggle_el),
        )
        .child(rows)
}
