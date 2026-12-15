// TrialBanner — Trial status with vector arc progress ring, Banner/Card/Pill variants,
// real CivilDate schedule & snooze filtering, floating overlays, and full keyboard navigation.
// Source-to-source pure-K port of KUI `registry/src/components/trial_banner.rs` & `extra_story/trial_banner.rs`.

namespace kui_trial_banner;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.draw;
import engine.path;
import engine.motion;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.flyout;
import primitives.form_dates;
import primitives.glyph;

let BREAKPOINT: f32 = 540.0;

enum TrialVariant {
    Banner,
    Card,
    Pill,
}

enum TrialCollapse {
    Pill,
    Hidden,
}

enum TrialSnooze {
    Tomorrow,
    ThreeDays,
    AtWarning,
}

struct TrialFeature {
    id: u8[..24] = [],
    label_en: u8[..48] = [],
    label_zh: u8[..48] = [],
    detail_en: u8[..32] = [],
    detail_zh: u8[..32] = [],
    glyph: kui::Glyph = kui::Glyph.Lock,
}

enum TrialEventKind {
    None,
    ComparePlans,
    ManageBilling,
    Dismissed,
    Snoozed,
    Upgraded,
}

struct TrialEvent {
    kind: TrialEventKind = TrialEventKind.None,
    choice: TrialSnooze = TrialSnooze.Tomorrow,
    until: kui::CivilDate = kui::CivilDate { year: 2026, month: 10, day: 28 },
    simulated: bool = true,
}

enum Status {
    Active,
    Warning,
    Expired,
    Upgraded,
}

struct Timing {
    reference: kui::CivilDate = kui::CivilDate { year: 2026, month: 10, day: 27 },
    end: kui::CivilDate = kui::CivilDate { year: 2026, month: 11, day: 5 },
    has_end: bool = false,
    left: i64 = 9,
    total: i64 = 14,
    warn_at: i64 = 3,
}

struct SnoozeOption {
    choice: TrialSnooze = TrialSnooze.Tomorrow,
    until: kui::CivilDate = kui::CivilDate { year: 2026, month: 10, day: 28 },
}

struct TrialBanner {
    initialized: bool = false,
    id: u8[..48] = [],
    variant: TrialVariant = TrialVariant.Banner,
    collapse: TrialCollapse = TrialCollapse.Pill,
    plan: u8[..24] = [],
    workspace: u8[..24] = [],
    features: TrialFeature[..8] = [],
    has_custom_features: bool = false,
    summary_en: u8[..96] = [],
    summary_zh: u8[..96] = [],
    has_summary: bool = false,
    timing: Timing = Timing {},
    dismissible: bool = true,
    snoozable: bool = true,
    collapsed: bool = false,
    open: bool = false,
    menu: bool = false,
    upgraded: bool = false,
    pending: bool = false,
    manual_payment: bool = false,
    payment_calls: i64 = 0,
    pending_started_at: f64 = 0.0,
    has_error: bool = false,
    error_text: u8[..96] = [],
    has_notice: bool = false,
    notice_en: u8[..96] = [],
    notice_zh: u8[..96] = [],
    last_event: TrialEvent = TrialEvent {},
    event_count: i64 = 0,
    angle: kui_ui::Slide = kui_ui::Slide {},
    urgency: kui_ui::Slide = kui_ui::Slide {},
    payment_width: kui_ui::Slide = kui_ui::Slide {},
    payment_width_init: bool = false,
    pill_width: kui_ui::Slide = kui_ui::Slide {},
    pill_width_init: bool = false,
    text_change: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    last_title: u8[..96] = [],
}

fn set_u8_24(dst: u8[..24]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 24); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_32(dst: u8[..32]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 32); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_48(dst: u8[..48]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 48); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_96(dst: u8[..96]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 96); while i < n { dst.push(s[i]); i += 1; } }

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn set_notice(st: TrialBanner&, en: const u8[:], zh: const u8[:]) {
    set_u8_96(st.notice_en, en);
    set_u8_96(st.notice_zh, zh);
    st.has_notice = true;
}

fn emit_event(st: TrialBanner&, ev: TrialEvent) {
    st.last_event = ev;
    st.event_count += 1;
}

fn timing_end(t: Timing) -> kui::CivilDate {
    if t.has_end { return t.end; }
    kui::add_days(t.reference, t.left as i32)
}

fn timing_status(t: Timing) -> Status {
    if t.left <= 0 { return Status.Expired; }
    if t.left <= t.warn_at { return Status.Warning; }
    Status.Active
}

fn timing_ratio(t: Timing) -> f32 {
    if t.left <= 0 { return 0.0; }
    kui_ui::clamp01((t.left as f32) / max(1, t.total))
}

fn current_status(st: const TrialBanner&) -> Status {
    if st.upgraded { return Status.Upgraded; }
    timing_status(st.timing)
}

fn weekday_en(d: kui::CivilDate) -> const u8[:] {
    let names: (const u8[:])[7] = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
    names[kui::weekday_sun0(d) as i64]
}

fn weekday_short_en(d: kui::CivilDate) -> const u8[:] {
    let names: (const u8[:])[7] = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
    names[kui::weekday_sun0(d) as i64]
}

fn month_short_en(m: i32) -> const u8[:] {
    let names: (const u8[:])[12] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
    names[max(0, min(11, (m - 1) as i64))]
}

fn format_date_en(d: kui::CivilDate, with_wk: bool) -> u8[>..] {
    var out: u8[>..] = [];
    if with_wk {
        format(out, weekday_short_en(d), ", ", month_short_en(d.month), " ", d.day);
    } else {
        format(out, month_short_en(d.month), " ", d.day);
    }
    out
}

fn format_date_zh(d: kui::CivilDate) -> u8[>..] {
    var out: u8[>..] = [];
    format(out, d.month, "月", d.day, "日");
    out
}

// Compute valid reminder options using real CivilDate math (matching Rust Timing::reminders).
fn compute_reminders(t: Timing) -> SnoozeOption[..3] {
    var out: SnoozeOption[..3] = [];
    let tomorrow = kui::add_days(t.reference, 1);
    out.push(SnoozeOption { choice: TrialSnooze.Tomorrow, until: tomorrow });

    let end = timing_end(t);
    let in_three = kui::add_days(t.reference, 3);
    if kui::date_cmp(in_three, end) < 0 {
        out.push(SnoozeOption { choice: TrialSnooze.ThreeDays, until: in_three });
    }
    if t.warn_at > 0 {
        let warning = kui::add_days(end, -(t.warn_at as i32));
        if kui::date_cmp(warning, t.reference) > 0
            && kui::date_cmp(warning, tomorrow) != 0
            && kui::date_cmp(warning, in_three) != 0
        {
            out.push(SnoozeOption { choice: TrialSnooze.AtWarning, until: warning });
        }
    }
    out
}

fn make_feature(
    id: const u8[:], l_en: const u8[:], l_zh: const u8[:],
    d_en: const u8[:], d_zh: const u8[:], g: kui::Glyph,
) -> TrialFeature {
    var f = TrialFeature { glyph: g };
    set_u8_24(f.id, id);
    set_u8_48(f.label_en, l_en);
    set_u8_48(f.label_zh, l_zh);
    set_u8_32(f.detail_en, d_en);
    set_u8_32(f.detail_zh, d_zh);
    f
}

fn init_default_features(st: TrialBanner&) {
    st.features.resize(4, TrialFeature {});
    st.features[0] = make_feature("sso", "Single sign-on with Okta", "Okta 单点登录", "", "", kui::Glyph.Lock);
    st.features[1] = make_feature("slack", "Slack alerts", "Slack 通知", "4 channels", "4 个频道", kui::Glyph.Bell);
    st.features[2] = make_feature("linear", "Linear issue sync", "Linear 问题同步", "148 issues", "148 个问题", kui::Glyph.Link);
    st.features[3] = make_feature("seats", "Team seats", "团队席位", "12 in use", "已使用 12 个", kui::Glyph.User);
}

fn new_banner(id: const u8[:] = "trial-banner") -> TrialBanner {
    var st = TrialBanner {
        initialized: true,
        variant: TrialVariant.Banner,
        collapse: TrialCollapse.Pill,
        timing: Timing {
            reference: kui::CivilDate { year: 2026, month: 10, day: 27 },
            end: kui::CivilDate { year: 2026, month: 11, day: 5 },
            has_end: false,
            left: 9,
            total: 14,
            warn_at: 3,
        },
        dismissible: true,
        snoozable: true,
    };
    set_u8_48(st.id, id);
    set_u8_24(st.plan, "Pro");
    set_u8_24(st.workspace, "Northwind");
    init_default_features(st);
    st.angle.reset(timing_ratio(st.timing));
    st.urgency.reset(0.0);
    st
}

fn set_schedule(
    st: TrialBanner&,
    today: kui::CivilDate,
    ends_at: kui::CivilDate,
    days_left: i64,
    trial_days: i64,
    reduced: bool = false,
) {
    st.timing.reference = today;
    st.timing.end = ends_at;
    st.timing.has_end = true;
    st.timing.left = days_left;
    st.timing.total = max(1, trial_days);
    st.angle.duration(timing_ratio(st.timing), 0.24, reduced);
    st.urgency.duration(if timing_status(st.timing) == Status.Warning { 1.0 } else { 0.0 }, 0.16, reduced);
}

fn set_variant(st: TrialBanner&, variant: TrialVariant) {
    st.variant = variant;
    st.open = false;
    st.menu = false;
}

fn is_expanded(st: const TrialBanner&) -> bool {
    st.open
}

fn submit_payment(st: TrialBanner&, now: f64) -> bool {
    if st.pending || st.upgraded { return false; }
    st.pending = true;
    st.pending_started_at = now;
    st.payment_calls += 1;
    st.has_error = false;
    set_notice(st, "Opening billing…", "正在打开账单…");
    true
}

fn complete_payment(st: TrialBanner&, ok: bool, err: const u8[:], simulated: bool = false) {
    if !st.pending { return; }
    st.pending = false;
    if ok {
        st.upgraded = true;
        st.has_error = false;
        st.menu = false;
        set_notice(st,
            if simulated { "Upgrade simulated. Nothing was charged." } else { "Upgraded." },
            if simulated { "已模拟升级，未产生费用。" } else { "已升级。" }
        );
        emit_event(st, TrialEvent { kind: TrialEventKind.Upgraded, simulated: simulated, .. });
    } else {
        st.has_error = true;
        if err.len > 0 { set_u8_96(st.error_text, err); }
        else { set_u8_96(st.error_text, "Could not start checkout."); }
    }
}

fn init_demo(st: TrialBanner&) {
    if st.initialized { return; }
    st = new_banner("trial-banner");
}

fn paint_arc(dl: kui_ui::DrawList&, cx: f32, cy: f32, radius: f32, ratio: f32, col: kgpui::Hsla) {
    if ratio <= 0.001 { return; }
    let steps = max(4, ceil(ratio * 52.0) as i64);
    var pb = kui_ui::PathBuilder { .. };
    let tau: f32 = 6.28318530718;
    var i: i64 = 0;
    while i <= steps {
        let theta = tau * (ratio * i / steps - 0.25);
        let pt = kui_ui::point(cx + cos(theta) * radius, cy + sin(theta) * radius);
        if i == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
        i += 1;
    }
    pb.stroke_into(dl, 2.0, col, true);
}

fn render_indicator(ui: kui_ui::Ui&, st: const TrialBanner&, size_px: f32, angle_val: f32, urg_val: f32, p: kui::Paint) -> kui_ui::El {
    let status = current_status(st);
    let warn_col = kui::theme_global().tokens.colors.warning;
    let col = p.ink.blend(warn_col.opacity(kui_ui::clamp01(urg_val)));

    if status == Status.Expired || status == Status.Upgraded {
        return kui_ui::div(ui).w(size_px).h(size_px).rounded(size_px * 0.5).bg(p.hover)
            .flex().items_center().justify_center().flex_none()
            .child(kui::glyph_icon(
                ui,
                if status == Status.Expired { kui::Glyph.Lock } else { kui::Glyph.Check },
                size_px * 0.52,
                if status == Status.Expired { p.secondary } else { p.success }
            ));
    }

    var dl = kui_ui::DrawList { .. };
    let c = size_px * 0.5;
    let r = c - 2.0;
    paint_arc(dl, c, c, r, 1.0, p.line);
    paint_arc(dl, c, c, r, kui_ui::clamp01(angle_val), col);

    var wrap = kui_ui::div(ui).w(size_px).h(size_px).relative()
        .flex().items_center().justify_center().flex_none()
        .child(kui_ui::div(ui).absolute().inset_0().child(kui_ui::canvas_el(ui, size_px, size_px, dl.vertices)));
    if size_px >= 28.0 {
        wrap = wrap.child(
            kui_ui::text_el(ui, str(st.timing.left))
                .text_size(if size_px > 30.0 { 16.0 } else { 11.0 })
                .font_semibold().text_color(col).whitespace_nowrap()
        );
    }
    wrap
}

fn render_heading(ui: kui_ui::Ui&, st: TrialBanner&, card: bool, p: kui::Paint, reduced: bool, zh: bool) -> kui_ui::El {
    let status = current_status(st);
    let days = st.timing.left;
    let day_w = if days == 1 { "day" } else { "days" };
    let end_d = timing_end(st.timing);
    let end_en = format_date_en(end_d, false);
    let dated_en = format_date_en(end_d, true);
    let wk_en = weekday_en(end_d);
    let end_zh = format_date_zh(end_d);
    let loss_en: const u8[:] = if st.has_summary { st.summary_en } else { "Okta SSO and 12 seats" };
    let loss_zh: const u8[:] = if st.has_summary { st.summary_zh } else { "Okta SSO 和 12 个席位" };

    let title = if zh {
        match status {
            .Active => str(st.plan, " 试用还剩 ", days, " 天"),
            .Warning => str(st.plan, " 试用将在 ", days, " 天后结束"),
            .Expired => str(st.plan, " 试用已结束"),
            .Upgraded => str("已升级至 ", st.plan),
        }
    } else {
        match status {
            .Active => str(days, " ", day_w, " left in your ", st.plan, " trial"),
            .Warning => str("Your ", st.plan, " trial ends in ", days, " ", day_w),
            .Expired => str("Your ", st.plan, " trial has ended"),
            .Upgraded => str("You're on ", st.plan),
        }
    };

    if st.last_title != title {
        let had = st.last_title.len > 0;
        set_u8_96(st.last_title, title);
        if had { st.text_change.restart(reduced); }
    }
    let tc_age, tc_act = st.text_change.time(0.16, reduced);
    if tc_act { ui.request_animation_frame(); }
    let tc_t = if tc_act { kui_ui::ease(tc_age / 0.16) } else { 1.0 };
    let tc_op = 0.68 + 0.32 * tc_t;
    let tc_dy = 2.0 * (1.0 - tc_t);

    let detail = if zh {
        match status {
            .Active => if card { str("结束于 ", end_zh) } else { str(end_zh, "后保留", loss_zh, "。") },
            .Warning => if card { str("结束于 ", end_zh) } else { str("你将在", end_zh, "失去", loss_zh, "。") },
            .Expired => if card { str("已于", end_zh, "结束") } else { str("免费版已暂停", loss_zh, "。") },
            .Upgraded => str("你的功能现已可用。"),
        }
    } else {
        match status {
            .Active => if card { str("Trial ends ", dated_en) } else { str("Keep ", loss_en, " after ", end_en, ".") },
            .Warning => if card { str("Ends ", dated_en) } else { str("On ", wk_en, " you lose ", loss_en, ".") },
            .Expired => if card { str("Ended ", dated_en) } else { str(loss_en, " are paused on Free.") },
            .Upgraded => str("Your features are ready to use."),
        }
    };

    kui_ui::div(ui).flex_1().min_w(0.0).flex().flex_col().gap(2.0).opacity(tc_op).top(tc_dy)
        .child(kui_ui::text_el(ui, title).text_size(14.0).line_height(20.0).font_semibold().text_color(p.ink))
        .child(kui_ui::text_el(ui, detail).text_size(13.0).line_height(18.0).text_color(p.secondary))
}

fn collapse_now(st: TrialBanner&, ev: TrialEvent, ui: kui_ui::Ui&) {
    st.collapsed = true;
    st.open = false;
    st.menu = false;
    emit_event(st, ev);
    if st.collapse == TrialCollapse.Pill {
        ui.set_focus(kui_ui::eid_hash("trial-pill"), ui.focus_visible);
    }
}

fn button_activated(ui: const kui_ui::Ui&, eid: u64) -> bool {
    if ui.was_clicked(eid) { return true; }
    if ui.is_focused(eid) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")) {
        return true;
    }
    false
}

fn render_utilities(ui: kui_ui::Ui&, st: TrialBanner&, p: kui::Paint, rad: f32, ring: kgpui::Hsla) -> kui_ui::El {
    let snooze_id = kui_ui::eid_hash("trial-snooze");
    let dismiss_id = kui_ui::eid_hash("trial-dismiss");
    let can_snooze = st.snoozable && !st.upgraded;
    let can_dismiss = st.open || st.dismissible;

    if can_snooze && button_activated(ui, snooze_id) {
        st.menu = !st.menu;
        if st.menu {
            ui.set_focus(kui_ui::eid_hash("trial-rem-0"), true);
        }
    }
    if can_dismiss && button_activated(ui, dismiss_id) {
        if st.open {
            st.open = false;
            st.menu = false;
            ui.set_focus(kui_ui::eid_hash("trial-pill"), ui.focus_visible);
        } else {
            set_notice(st, "Trial banner dismissed.", "已关闭试用横幅。");
            collapse_now(st, TrialEvent { kind: TrialEventKind.Dismissed, .. }, ui);
        }
    }

    var utils = kui_ui::div(ui).flex().items_center().gap(2.0).flex_none();
    if can_snooze {
        utils = utils.child(
            kui_ui::div(ui).id_u64(snooze_id)
                .role(kgpui::Role.Button).aria_label(kui::tr(ui, "Snooze", "稍后提醒"))
                .expanded(st.menu).tab_index(0)
                .w(36.0).h(36.0).rounded(rad).hover_bg(p.hover).focus_ring(ring)
                .flex().items_center().justify_center().cursor_pointer()
                .child(kui::glyph_icon(ui, kui::Glyph.Clock, 16.0, p.faint))
        );
    }
    if can_dismiss {
        let close_aria = if st.open { kui::tr(ui, "Close", "关闭") } else { kui::tr(ui, "Dismiss", "收起") };
        utils = utils.child(
            kui_ui::div(ui).id_u64(dismiss_id)
                .role(kgpui::Role.Button).aria_label(close_aria).tab_index(0)
                .w(36.0).h(36.0).rounded(rad).hover_bg(p.hover).focus_ring(ring)
                .flex().items_center().justify_center().cursor_pointer()
                .child(kui::glyph_icon(ui, kui::Glyph.Close, 16.0, p.faint))
        );
    }
    utils
}

fn render_primary_and_compare(
    ui: kui_ui::Ui&, st: TrialBanner&, now: f64, height: f32, card: bool,
    p: kui::Paint, rad: f32, ring: kgpui::Hsla, reduced: bool, zh: bool,
) -> kui_ui::El, kui_ui::El {
    let status = current_status(st);
    let prim_id = kui_ui::eid_hash("trial-primary");
    let cmp_id = kui_ui::eid_hash("trial-compare");

    if button_activated(ui, prim_id) && !st.pending {
        if st.upgraded {
            set_notice(st, "Simulated: open billing settings.", "模拟打开账单设置。");
            emit_event(st, TrialEvent { kind: TrialEventKind.ManageBilling, .. });
        } else {
            let _ = submit_payment(st, now);
        }
    }
    if !st.upgraded && button_activated(ui, cmp_id) {
        set_notice(st, "Simulated: open the plans page.", "模拟打开方案页。");
        emit_event(st, TrialEvent { kind: TrialEventKind.ComparePlans, .. });
    }

    let prim_lbl = if st.upgraded {
        str(kui::tr(ui, "Manage billing", "管理账单"))
    } else if st.pending {
        str(kui::tr(ui, "Opening billing…", "正在打开账单…"))
    } else if st.has_error {
        str(kui::tr(ui, "Try again", "重试"))
    } else if status == Status.Expired {
        if zh { str("升级至 ", st.plan) } else { str("Upgrade to ", st.plan) }
    } else {
        str(kui::tr(ui, "Add payment method", "添加付款方式"))
    };

    var primary = kui_ui::div(ui).id_u64(prim_id)
        .role(kgpui::Role.Button).aria_label(prim_lbl).tab_index(0).busy(st.pending)
        .h(height).rounded(rad)
        .bg(p.bright).hover_bg(kui::primary_hover(p, 0.12)).focus_ring(ring)
        .flex().items_center().justify_center()
        .cursor(if st.pending { kgpui::CursorStyle.Arrow } else { kgpui::CursorStyle.PointingHand })
        .child(kui_ui::text_el(ui, prim_lbl).text_size(14.0).font_medium().text_color(p.inverse).whitespace_nowrap());

    if card {
        primary = primary.w_full().px_pad(14.0);
    } else {
        let target_w = ceil(kui_ui::measure_text_width(prim_lbl, 14.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium)) + 26.0;
        if !st.payment_width_init {
            st.payment_width.reset(target_w);
            st.payment_width_init = true;
        }
        st.payment_width.duration(target_w, 0.24, reduced);
        let pw, pmov = st.payment_width.value(reduced);
        if pmov { ui.request_animation_frame(); }
        primary = primary.w(max(96.0, pw)).overflow_hidden().flex_none();
    }

    let compare = kui_ui::div(ui).id_u64(cmp_id)
        .role(kgpui::Role.Button).aria_label(kui::tr(ui, "Compare plans", "比较方案")).tab_index(0)
        .when(card) { it.w_full() }
        .h(height).px_pad(12.0).rounded(rad)
        .bg(kgpui::transparent_black()).hover_bg(p.hover).focus_ring(ring)
        .flex().items_center().justify_center().cursor_pointer().flex_none()
        .child(kui_ui::text_el(ui, kui::tr(ui, "Compare plans", "比较方案")).text_size(14.0).font_medium().text_color(p.secondary).whitespace_nowrap());

    return primary, compare;
}

fn render_card_panel(
    ui: kui_ui::Ui&, st: TrialBanner&, now: f64, angle_val: f32, urg_val: f32,
    p: kui::Paint, rad: f32, ring: kgpui::Hsla, reduced: bool, zh: bool,
) -> kui_ui::El {
    let status = current_status(st);
    let utils = render_utilities(ui, st, p, rad, ring);
    let primary, compare = render_primary_and_compare(ui, st, now, 44.0, true, p, rad, ring, reduced, zh);
    let role = if st.open { kgpui::Role.Dialog } else { kgpui::Role.Region };

    var card = kui_ui::div(ui).id("trial-card").role(role)
        .w(min(340.0, max(240.0, ui.viewport_w - 24.0))).p(16.0).rounded(rad).relative()
        .bg(p.panel).border_1().border_color(p.line)
        .when(st.open) { it.shadow_lg() }
        .flex().flex_col()
        .child(render_indicator(ui, st, 40.0, angle_val, urg_val, p))
        .child(utils.absolute().top(10.0).right(10.0))
        .child(kui_ui::div(ui).mt(12.0).w_full().child(render_heading(ui, st, true, p, reduced, zh)));

    if !st.upgraded {
        let end_d = timing_end(st.timing);
        let feat_title = if zh {
            match status {
                .Warning => str("你将在 ", format_date_zh(end_d), " 失去以下功能"),
                .Expired => str(st.workspace, " 使用免费版期间暂停"),
                _ => str("添加付款方式以保留"),
            }
        } else {
            match status {
                .Warning => str("You lose these on ", weekday_en(end_d)),
                .Expired => str("Paused while ", st.workspace, " is on Free"),
                _ => str("Add a card to keep"),
            }
        };

        var feats = kui_ui::div(ui).role(kgpui::Role.List).w_full().mt(12.0).pt(12.0).border_t_1().border_color(p.line)
            .flex().flex_col().gap(4.0)
            .child(kui_ui::text_el(ui, feat_title).text_size(12.0).font_medium().text_color(p.secondary));
        var fi: i64 = 0;
        while fi < st.features.len {
            let f = st.features[fi];
            let flbl = kui::tr(ui, f.label_en, f.label_zh);
            let fdet = kui::tr(ui, f.detail_en, f.detail_zh);
            feats = feats.child(
                kui_ui::div(ui).role(kgpui::Role.ListItem).w_full().min_h(32.0)
                    .flex().items_center().justify_between().gap(8.0)
                    .child(
                        kui_ui::div(ui).flex().items_center().gap(8.0).min_w(0.0)
                            .child(kui::glyph_icon(ui, f.glyph, 14.0, p.secondary))
                            .child(kui_ui::text_el(ui, flbl).text_size(13.0).text_color(p.ink).truncate())
                    )
                    .when(fdet.len > 0) {
                        it.child(kui_ui::text_el(ui, fdet).text_size(13.0).text_color(p.secondary).whitespace_nowrap())
                    }
            );
            fi += 1;
        }
        card = card.child(feats);
    }

    var btns = kui_ui::div(ui).w_full().mt(12.0).flex().flex_col().gap(6.0).child(primary);
    if !st.upgraded { btns = btns.child(compare); }
    card = card.child(btns);

    if st.has_error {
        card = card.child(
            kui_ui::div(ui).id("trial-error").role(kgpui::Role.Alert).mt(8.0)
                .child(kui_ui::text_el(ui, st.error_text).text_size(12.5).text_color(p.danger))
        );
    }
    card
}

fn render(st: TrialBanner&, ui: kui_ui::Ui&) -> kui_ui::El {
    init_demo(st);

    let reduced = is_reduced(ui);
    let zh = is_zh(ui);
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let ring = kui::theme_global().tokens.colors.focus_outline;
    let now = kui_ui::now_secs();

    // Auto-settle simulated payment after 0.9s (always ticks even in reduced motion)
    if st.pending && !st.manual_payment {
        if now - st.pending_started_at >= 0.9 {
            complete_payment(st, true, "", true);
        } else {
            ui.request_animation_frame();
        }
    } else if st.pending {
        ui.request_animation_frame();
    }

    let ang_val, a_act = st.angle.value(reduced);
    let urg_val, u_act = st.urgency.value(reduced);
    if a_act || u_act { ui.request_animation_frame(); }

    let reminders = compute_reminders(st.timing);

    // Keyboard & outside-click handling for Snooze menu and Pill popover
    if st.menu {
        let snooze_id = kui_ui::eid_hash("trial-snooze");
        let menu_id = kui_ui::eid_hash("trial-snooze-menu");
        if ui.key_pressed_named("Escape") {
            st.menu = false;
            ui.set_focus(snooze_id, true);
        } else if ui.mouse_down_outside2(ui.bounds_of(menu_id), ui.bounds_of(snooze_id)) {
            st.menu = false;
        } else {
            var cur_idx: i64 = -1;
            var ri: i64 = 0;
            while ri < reminders.len {
                if ui.is_focused(kui_ui::eid_hash(str("trial-rem-", ri))) { cur_idx = ri; break; }
                ri += 1;
            }
            if cur_idx >= 0 {
                if ui.key_pressed_named("Down") {
                    let nxt = (cur_idx + 1) % reminders.len;
                    ui.set_focus(kui_ui::eid_hash(str("trial-rem-", nxt)), true);
                } else if ui.key_pressed_named("Up") {
                    let nxt = (cur_idx - 1 + reminders.len) % reminders.len;
                    ui.set_focus(kui_ui::eid_hash(str("trial-rem-", nxt)), true);
                } else if ui.key_pressed_named("Home") {
                    ui.set_focus(kui_ui::eid_hash("trial-rem-0"), true);
                } else if ui.key_pressed_named("End") {
                    ui.set_focus(kui_ui::eid_hash(str("trial-rem-", reminders.len - 1)), true);
                }
            }
        }
    } else if st.open {
        let pill_id = kui_ui::eid_hash("trial-pill");
        let card_id = kui_ui::eid_hash("trial-card");
        if ui.key_pressed_named("Escape") {
            st.open = false;
            ui.set_focus(pill_id, true);
        } else if ui.mouse_down_outside2(ui.bounds_of(card_id), ui.bounds_of(pill_id)) {
            st.open = false;
        }
    }

    // If collapsed with Hidden mode, render empty container
    if st.collapsed && st.collapse == TrialCollapse.Hidden {
        return kui_ui::div(ui).id("trial-hidden").w(0.0).h(0.0);
    }

    var root = kui_ui::div(ui).w_full().relative().flex().flex_col().items_center().gap(10.0);

    if st.collapsed || st.variant == TrialVariant.Pill {
        let pill_id = kui_ui::eid_hash("trial-pill");
        if button_activated(ui, pill_id) {
            st.open = !st.open;
            st.menu = false;
            if st.open {
                ui.set_focus(kui_ui::eid_hash("trial-primary"), ui.focus_visible);
            } else {
                ui.set_focus(pill_id, ui.focus_visible);
            }
        }
        let status = current_status(st);
        let cap = match status {
            .Upgraded => str(st.plan),
            .Expired => str(kui::tr(ui, "Trial ended", "试用已结束")),
            _ => if zh {
                str("剩 ", st.timing.left, " 天")
            } else {
                str(st.timing.left, if st.timing.left == 1 { " day left" } else { " days left" })
            },
        };
        let target_pw = ceil(kui_ui::measure_text_width(cap, 13.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium)) + 54.0;
        if !st.pill_width_init {
            st.pill_width.reset(target_pw);
            st.pill_width_init = true;
        }
        st.pill_width.duration(target_pw, 0.24, reduced);
        let pw, pmov = st.pill_width.value(reduced);
        if pmov { ui.request_animation_frame(); }

        root = root.child(
            kui_ui::div(ui).id_u64(pill_id)
                .role(kgpui::Role.Button).aria_label(cap).expanded(st.open).tab_index(0)
                .h(36.0).w(max(86.0, pw)).px_pad(14.0).rounded(18.0)
                .bg(p.panel).hover_bg(p.hover).border_1().border_color(p.line).focus_ring(ring)
                .flex().items_center().justify_center().gap(8.0).cursor_pointer().flex_none()
                .child(render_indicator(ui, st, 18.0, ang_val, urg_val, p))
                .child(kui_ui::text_el(ui, cap).text_size(13.0).font_medium().text_color(p.ink).whitespace_nowrap())
        );
        if st.open {
            root = root.child(render_card_panel(ui, st, now, ang_val, urg_val, p, rad, ring, reduced, zh));
        }
    } else if st.variant == TrialVariant.Card {
        root = root.child(render_card_panel(ui, st, now, ang_val, urg_val, p, rad, ring, reduced, zh));
    } else {
        // Banner variant with exact 540px breakpoint on measured width
        let banner_id_str: const u8[:] = if st.id.len > 0 { st.id } else { "trial-banner" };
        let banner_eid = kui_ui::eid_hash(banner_id_str);
        let bw = ui.bounds_of(banner_eid).size.width;
        let avail_w = if bw > 1.0 { bw } else { ui.viewport_w };
        let narrow = avail_w < BREAKPOINT;

        let heading = render_heading(ui, st, false, p, reduced, zh);
        let primary, compare = render_primary_and_compare(ui, st, now, 36.0, false, p, rad, ring, reduced, zh);
        let utils = render_utilities(ui, st, p, rad, ring);

        var acts = kui_ui::div(ui).flex().items_center().gap(4.0);
        if narrow { acts = acts.flex_wrap(); } else { acts = acts.flex_none(); }
        if !st.upgraded { acts = acts.child(compare); }
        acts = acts.child(primary);

        let inner = if narrow {
            kui_ui::div(ui).w_full().flex().flex_col().gap(12.0)
                .child(
                    kui_ui::div(ui).w_full().flex().items_start().gap(12.0)
                        .child(kui_ui::div(ui).mt(6.0).flex_none().child(render_indicator(ui, st, 28.0, ang_val, urg_val, p)))
                        .child(heading.min_h(61.0))
                        .child(utils)
                )
                .child(acts.ml(40.0))
        } else {
            kui_ui::div(ui).w_full().flex().items_center().gap(10.0)
                .child(render_indicator(ui, st, 28.0, ang_val, urg_val, p))
                .child(heading)
                .child(acts)
                .child(utils)
        };

        var banner_el = kui_ui::div(ui).id_u64(banner_eid).role(kgpui::Role.Region)
            .w_full().pl(14.0).pr(8.0).pt(12.0).pb(14.0).rounded(rad)
            .bg(p.panel).border_1().border_color(p.line)
            .flex().flex_col()
            .child(inner);
        if st.has_error {
            banner_el = banner_el.child(
                kui_ui::div(ui).id("trial-error").role(kgpui::Role.Alert).mt(8.0)
                    .child(kui_ui::text_el(ui, st.error_text).text_size(12.5).text_color(p.danger))
            );
        }
        root = root.child(banner_el);
    }

    // Floating snooze menu popover (shadow_lg, w(220), items h(36), real CivilDate labels)
    if st.menu {
        var menu_box = kui_ui::div(ui).id("trial-snooze-menu").role(kgpui::Role.Menu)
            .w(220.0).p(4.0).rounded(rad)
            .bg(p.panel).border_1().border_color(p.line).shadow_lg()
            .flex().flex_col().gap(2.0);
        var oi: i64 = 0;
        while oi < reminders.len {
            let opt = reminders[oi];
            let oid = kui_ui::eid_hash(str("trial-rem-", oi));
            if button_activated(ui, oid) {
                let d_en = format_date_en(opt.until, false);
                let d_zh = format_date_zh(opt.until);
                set_notice(st, str("Reminder set for ", d_en), str("提醒日期 ", d_zh));
                collapse_now(st, TrialEvent { kind: TrialEventKind.Snoozed, choice: opt.choice, until: opt.until, .. }, ui);
            }
            let olbl = match opt.choice {
                .Tomorrow => str(kui::tr(ui, "Remind me tomorrow", "明天提醒我")),
                .ThreeDays => str(kui::tr(ui, "Remind me in 3 days", "3 天后提醒我")),
                .AtWarning => if zh {
                    str("剩 ", st.timing.warn_at, " 天时提醒我")
                } else {
                    str("Remind me when ", st.timing.warn_at, if st.timing.warn_at == 1 { " day is left" } else { " days are left" })
                },
            };
            menu_box = menu_box.child(
                kui_ui::div(ui).id_u64(oid).role(kgpui::Role.MenuItem).aria_label(olbl).tab_index(0)
                    .w_full().h(36.0).px_pad(10.0).rounded(max(4.0, rad - 2.0))
                    .hover_bg(p.hover).focus_ring(ring)
                    .flex().items_center().cursor_pointer()
                    .child(kui_ui::text_el(ui, olbl).text_size(13.0).text_color(p.ink).whitespace_nowrap())
            );
            oi += 1;
        }
        let anchor = ui.bounds_of(kui_ui::eid_hash("trial-snooze"));
        if anchor.size.width > 0.0 {
            let root_b = ui.bounds_of(kui_ui::eid_hash("trial-root"));
            let pt = kui::place_flyout(anchor, 220.0, reminders.len * 38.0 + 10.0, ui.viewport_w, ui.viewport_h, kui::FlyoutSide.Bottom, kui::FlyoutAlign.End, 6.0, 8.0);
            let rel_x = pt.x - root_b.origin.x;
            let rel_y = pt.y - root_b.origin.y;
            root = root.child(menu_box.absolute().left(rel_x).top(rel_y));
        } else {
            root = root.child(menu_box);
        }
    }

    root.id("trial-root")
}

var preview_states: TrialBanner[24] = [TrialBanner {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let st .= preview_states[ui.preview_slot];
    if kui_ui::begin_demo(ui, "demo:trial_banner:session") {
        st = new_banner("trial-banner");
    }
    init_demo(st);

    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let reduced = is_reduced(ui);

    // Demo toolbar: Variant segmented (preserves state via set_variant) + Trial days segmented
    var var_seg = kui_ui::div(ui).p(3.0).rounded(rad).bg(p.panel).border_1().border_color(p.line)
        .flex().items_center().gap(2.0);
    let vars: TrialVariant[3] = [TrialVariant.Banner, TrialVariant.Card, TrialVariant.Pill];
    for vi in 0..3 {
        let vid = kui_ui::eid_hash(str("trial-var-", vi));
        if ui.was_clicked(vid) {
            set_variant(st, vars[vi]);
        }
        let active = st.variant == vars[vi];
        let vlbl = if vi == 0 { kui::tr(ui, "Banner", "横幅") }
            else if vi == 1 { kui::tr(ui, "Sidebar card", "侧栏卡片") }
            else { kui::tr(ui, "Pill", "胶囊") };
        var_seg = var_seg.child(
            kui_ui::div(ui).id_u64(vid).h(28.0).px_pad(10.0).rounded(max(4.0, rad - 2.0))
                .bg(if active { p.bright } else { kui_ui::transparent_black() })
                .flex().items_center().cursor_pointer().flex_none()
                .child(kui_ui::text_el(ui, vlbl).text_size(12.0).font_medium().text_color(if active { p.inverse } else { p.secondary }).whitespace_nowrap())
        );
    }

    var day_seg = kui_ui::div(ui).p(3.0).rounded(rad).bg(p.panel).border_1().border_color(p.line)
        .flex().items_center().gap(2.0);
    let dvals: i64[3] = [9, 2, 0];
    for di in 0..3 {
        let did = kui_ui::eid_hash(str("trial-days-", di));
        if ui.was_clicked(did) {
            let today = kui::CivilDate { year: 2026, month: 10, day: 27 };
            let end_d = kui::add_days(today, dvals[di] as i32);
            st.upgraded = false;
            st.collapsed = false;
            st.has_error = false;
            st.has_notice = false;
            set_schedule(st, today, end_d, dvals[di], 14, reduced);
        }
        let active = st.timing.left == dvals[di] && !st.upgraded;
        let dlbl = if di == 0 { kui::tr(ui, "9 days left", "剩 9 天") }
            else if di == 1 { kui::tr(ui, "2 days left", "剩 2 天") }
            else { kui::tr(ui, "Expired", "已结束") };
        day_seg = day_seg.child(
            kui_ui::div(ui).id_u64(did).h(28.0).px_pad(10.0).rounded(max(4.0, rad - 2.0))
                .bg(if active { p.bright } else { kui_ui::transparent_black() })
                .flex().items_center().cursor_pointer().flex_none()
                .child(kui_ui::text_el(ui, dlbl).text_size(12.0).font_medium().text_color(if active { p.inverse } else { p.secondary }).whitespace_nowrap())
        );
    }

    let toolbar = kui_ui::div(ui).w_full().flex().items_center().justify_center().gap(12.0).flex_wrap()
        .child(var_seg)
        .child(day_seg);

    let main_el = render(st, ui);
    var stage = kui_ui::div(ui).w_full().flex().flex_col().items_center().gap(18.0).p(16.0).bg(p.stage).rounded(rad)
        .child(toolbar)
        .child(kui_ui::div(ui).w_full().max_w(720.0).flex().flex_col().items_center().child(main_el));
    if st.has_notice {
        stage = stage.child(
            kui_ui::text_el(ui, kui::tr(ui, st.notice_en, st.notice_zh)).text_size(12.0).text_color(p.secondary)
        );
    }
    stage
}
