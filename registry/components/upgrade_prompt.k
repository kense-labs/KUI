// UpgradePrompt — Usage-limit upgrade card composing AnimatedCounter and BillingToggle,
// height-locked across Offer/Reminder/Success/Error panels, with panel crossfade,
// spring meter reveal, dynamic model brand marks, and full ARIA.
// Exact 1:1 pure-K port of KUI registry/src/components/upgrade_prompt.rs
// and apps/story/src/extra_story/upgrade_prompt.rs.

namespace kui_upgrade_prompt;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.brand_mark;
import components.animated_counter;
import components.billing_toggle;

enum BillingPeriod {
    Monthly,
    Yearly,
}

struct UpgradeFeature {
    id: u8[..48] = [],
    label: u8[..96] = [],
}

struct UpgradeLimit {
    label: u8[..48] = [],
    value: u8[..64] = [],
}

struct UpgradePlan {
    name: u8[..48] = [],
    currency: u8[..16] = [],
    monthly: u64 = 2000,
    yearly_per_month: u64 = 1600,
    limit: u64 = 2000,
    features: UpgradeFeature[..24] = [],
    limits: UpgradeLimit[..16] = [],
}

struct UpgradePromptOptions {
    used: u64 = 50,
    limit: u64 = 50,
    unit: u8[..48] = [],
    resets_on: u8[..48] = [],
    plan: UpgradePlan = UpgradePlan {},
    default_interval: BillingPeriod = BillingPeriod.Yearly,
    has_controlled_interval: bool = false,
    controlled_interval: BillingPeriod = BillingPeriod.Yearly,
    has_title: bool = false,
    title: u8[..128] = [],
    has_description: bool = false,
    description: u8[..224] = [],
}

struct UpgradeSelection {
    plan: u8[..48] = [],
    interval: BillingPeriod = BillingPeriod.Yearly,
    amount: u64 = 0,
    currency: u8[..16] = [],
}

enum UpgradeEventKind {
    None,
    IntervalChanged,
    Dismissed,
    Upgraded,
    Continued,
    UpgradeRequested,
}

struct UpgradeEvent {
    kind: UpgradeEventKind = UpgradeEventKind.None,
    interval: BillingPeriod = BillingPeriod.Yearly,
    selection: UpgradeSelection = UpgradeSelection {},
}

enum Panel {
    Offer,
    Success,
    Reminder,
}

struct UpgradePrompt {
    options: UpgradePromptOptions = UpgradePromptOptions {},
    interval: BillingPeriod = BillingPeriod.Yearly,
    billing: kui_billing_toggle::BillingToggle = kui_billing_toggle::BillingToggle { id_str: "upgrade-billing", .. },
    price: kui_animated_counter::AnimatedCounter = kui_animated_counter::AnimatedCounter { id_str: "upgrade-price-val", .. },
    host_payment: bool = false,
    pending: bool = false,
    pending_started_at: f64 = 0.0,
    pending_selection: UpgradeSelection = UpgradeSelection {},
    has_receipt: bool = false,
    receipt: UpgradeSelection = UpgradeSelection {},
    has_error: bool = false,
    error: u8[..160] = [],
    panel: Panel = Panel.Offer,
    previous_panel: Panel = Panel.Offer,
    panel_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    spinner_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    meter: kui_ui::Slide = kui_ui::Slide {},
    revealed: bool = false,
    last_event: UpgradeEvent = UpgradeEvent {},
    demo_zh: bool = false,
}

fn cpy16(dst: u8[..16]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 16) { dst.push(s[i]); i += 1; } }
fn cpy48(dst: u8[..48]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 48) { dst.push(s[i]); i += 1; } }
fn cpy64(dst: u8[..64]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 64) { dst.push(s[i]); i += 1; } }
fn cpy96(dst: u8[..96]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 96) { dst.push(s[i]); i += 1; } }
fn cpy128(dst: u8[..128]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 128) { dst.push(s[i]); i += 1; } }
fn cpy160(dst: u8[..160]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 160) { dst.push(s[i]); i += 1; } }
fn cpy224(dst: u8[..224]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 224) { dst.push(s[i]); i += 1; } }

fn upgrade_feature_new(id: const u8[:], label: const u8[:]) -> UpgradeFeature {
    var f = UpgradeFeature {};
    cpy48(f.id, id);
    cpy96(f.label, label);
    f
}

fn upgrade_limit_new(label: const u8[:], value: const u8[:]) -> UpgradeLimit {
    var l = UpgradeLimit {};
    cpy48(l.label, label);
    cpy64(l.value, value);
    l
}

fn upgrade_plan_new(name: const u8[:], monthly: u64, yearly_per_month: u64, limit: u64, currency: const u8[:] = "USD") -> UpgradePlan {
    var p = UpgradePlan { monthly: monthly, yearly_per_month: yearly_per_month, limit: limit, .. };
    cpy48(p.name, name);
    cpy16(p.currency, currency);
    p
}

fn clone_plan(src: const UpgradePlan&) -> UpgradePlan {
    var out = UpgradePlan {
        monthly: src.monthly,
        yearly_per_month: src.yearly_per_month,
        limit: src.limit,
        ..
    };
    cpy48(out.name, src.name);
    cpy16(out.currency, src.currency);
    out.features.resize(src.features.len, UpgradeFeature {});
    var i: i64 = 0;
    while i < src.features.len { out.features[i] = src.features[i]; i += 1; }
    out.limits.resize(src.limits.len, UpgradeLimit {});
    i = 0;
    while i < src.limits.len { out.limits[i] = src.limits[i]; i += 1; }
    out
}

fn clone_options(src: const UpgradePromptOptions&) -> UpgradePromptOptions {
    var out = UpgradePromptOptions {
        used: src.used,
        limit: src.limit,
        plan: clone_plan(src.plan),
        default_interval: src.default_interval,
        has_controlled_interval: src.has_controlled_interval,
        controlled_interval: src.controlled_interval,
        has_title: src.has_title,
        has_description: src.has_description,
        ..
    };
    cpy48(out.unit, src.unit);
    cpy48(out.resets_on, src.resets_on);
    cpy128(out.title, src.title);
    cpy224(out.description, src.description);
    out
}

fn currency_prefix(code: const u8[:]) -> u8[..20] {
    var out: u8[..20] = [];
    if code == "USD" || code.len == 0 { out.append("$"); return out; }
    if code == "EUR" { out.append("€"); return out; }
    if code == "GBP" { out.append("£"); return out; }
    if code == "JPY" || code == "CNY" { out.append("¥"); return out; }
    var i: i64 = 0;
    while i < min(code.len, 16) { out.push(code[i]); i += 1; }
    out.append(" ");
    out
}

fn plan_price(plan: const UpgradePlan&, period: BillingPeriod) -> u64 {
    if period == BillingPeriod.Monthly { plan.monthly } else { plan.yearly_per_month }
}

fn plan_savings_pct(plan: const UpgradePlan&) -> i64 {
    if plan.monthly == 0 || plan.yearly_per_month >= plan.monthly { return 0; }
    let saving = plan.monthly - plan.yearly_per_month;
    ((100 * saving + plan.monthly / 2) / plan.monthly) as i64
}

fn to_toggle_period(p: BillingPeriod) -> kui_billing_toggle::BillingPeriod {
    if p == BillingPeriod.Monthly { kui_billing_toggle::BillingPeriod.Monthly } else { kui_billing_toggle::BillingPeriod.Annual }
}

fn from_toggle_period(p: kui_billing_toggle::BillingPeriod) -> BillingPeriod {
    if p == kui_billing_toggle::BillingPeriod.Monthly { BillingPeriod.Monthly } else { BillingPeriod.Yearly }
}

fn new(options: const UpgradePromptOptions&) -> UpgradePrompt {
    let opts = clone_options(options);
    let interval = if opts.has_controlled_interval { opts.controlled_interval } else { opts.default_interval };
    let dec: i64 = if (opts.plan.monthly % 100) != 0 || (opts.plan.yearly_per_month % 100) != 0 { 2 } else { 0 };
    let c_pfx = currency_prefix(opts.plan.currency);
    let pfx_const: const u8[:] = if opts.plan.currency == "EUR" { "€" }
        else if opts.plan.currency == "GBP" { "£" }
        else if opts.plan.currency == "JPY" || opts.plan.currency == "CNY" { "¥" }
        else { "$" };
    let _ = c_pfx;
    let savings_pct = plan_savings_pct(opts.plan);
    let sav_str: const u8[:] = if savings_pct == 20 { "−20%" }
        else if savings_pct == 15 { "−15%" }
        else if savings_pct == 25 { "−25%" }
        else if savings_pct == 10 { "−10%" }
        else if savings_pct == 30 { "−30%" }
        else { "" };

    let bt = kui_billing_toggle::new("upgrade-billing", to_toggle_period(interval), sav_str)
        .with_hide_label(true)
        .with_labels("Monthly", "Yearly")
        .with_inline_badge(true);

    let price_c = kui_animated_counter::new("upgrade-price-val", plan_price(opts.plan, interval) / 100.0)
        .with_prefix(pfx_const)
        .with_size(18.0)
        .with_decimals(dec)
        .with_wheel_style(24.0 / 18.0, 0.0, kui_ui::FontWeight.Medium)
        .with_wheel_duration(0.28)
        .with_accessibility(false);

    UpgradePrompt {
        options: opts,
        interval: interval,
        billing: bt,
        price: price_c,
        host_payment: false,
        pending: false,
        panel: Panel.Offer,
        previous_panel: Panel.Offer,
        meter: kui_ui::slide_new(0.0),
        revealed: false,
        ..
    }
}

fn with_host_payment(st: UpgradePrompt, enabled: bool) -> UpgradePrompt {
    UpgradePrompt { host_payment: enabled, ..st }
}

fn set_interval(st: UpgradePrompt&, interval: BillingPeriod) {
    if st.interval == interval { return; }
    st.interval = interval;
    if st.options.has_controlled_interval {
        st.options.controlled_interval = interval;
    }
    st.billing.set_period(to_toggle_period(interval));
    st.price.set_value(plan_price(st.options.plan, interval) / 100.0);
}

fn set_usage(st: UpgradePrompt&, used: u64, limit: u64) {
    st.options.used = used;
    st.options.limit = limit;
}

fn selection(st: const UpgradePrompt&) -> UpgradeSelection {
    let mult: u64 = if st.interval == BillingPeriod.Yearly { 12 } else { 1 };
    var sel = UpgradeSelection {
        interval: st.interval,
        amount: plan_price(st.options.plan, st.interval) * mult,
        ..
    };
    cpy48(sel.plan, st.options.plan.name);
    cpy16(sel.currency, st.options.plan.currency);
    sel
}

fn show(st: UpgradePrompt&, panel: Panel, ui: kui_ui::Ui&, rm: bool) {
    if st.panel != panel {
        st.previous_panel = st.panel;
        st.panel = panel;
        st.panel_clock.restart(rm);
        st.billing.set_disabled(panel != Panel.Offer);
        ui.set_focus(kui_ui::eid_hash("upgrade-primary"));
    }
}

fn start(st: UpgradePrompt&, now: f64, rm: bool) -> bool {
    if st.panel != Panel.Offer || st.pending { return false; }
    st.has_error = false;
    st.error.resize(0);
    st.pending = true;
    st.pending_started_at = now;
    st.pending_selection = selection(st);
    st.billing.set_disabled(true);
    st.spinner_clock.restart(rm);
    st.last_event = UpgradeEvent {
        kind: UpgradeEventKind.UpgradeRequested,
        interval: st.interval,
        selection: st.pending_selection,
    };
    true
}

fn resolve_upgrade_ok(st: UpgradePrompt&, ui: kui_ui::Ui&, rm: bool) -> bool {
    if !st.pending { return false; }
    st.pending = false;
    st.has_receipt = true;
    st.receipt = st.pending_selection;
    show(st, Panel.Success, ui, rm);
    st.last_event = UpgradeEvent {
        kind: UpgradeEventKind.Upgraded,
        interval: st.receipt.interval,
        selection: st.receipt,
    };
    true
}

fn resolve_upgrade_err(st: UpgradePrompt&, msg: const u8[:], ui: kui_ui::Ui&) -> bool {
    if !st.pending { return false; }
    st.pending = false;
    st.has_error = true;
    if msg.len > 0 {
        cpy160(st.error, msg);
    } else {
        cpy160(st.error, kui::tr(ui, "The upgrade failed. Please try again.", "升级失败，请重试。"));
    }
    st.billing.set_disabled(false);
    ui.set_focus(kui_ui::eid_hash("upgrade-primary"));
    true
}

fn format_digits(n: u64) -> u8[..24] {
    let raw = str(n);
    var out: u8[..24] = [];
    var i: i64 = 0;
    while i < raw.len {
        if i > 0 && ((raw.len - i) % 3) == 0 && out.len < 24 { out.push(','); }
        if out.len < 24 { out.push(raw[i]); }
        i += 1;
    }
    out
}

fn format_money_plan(plan: const UpgradePlan&, amount: u64) -> u8[..32] {
    var out: u8[..32] = [];
    let pfx = currency_prefix(plan.currency);
    var i: i64 = 0;
    while i < pfx.len && out.len < 32 { out.push(pfx[i]); i += 1; }
    let whole = format_digits(amount / 100);
    i = 0;
    while i < whole.len && out.len < 32 { out.push(whole[i]); i += 1; }
    let rem = amount % 100;
    if rem != 0 {
        if out.len < 32 { out.push('.'); }
        if rem < 10 && out.len < 32 { out.push('0'); }
        let rs = str(rem);
        i = 0;
        while i < rs.len && out.len < 32 { out.push(rs[i]); i += 1; }
    }
    out
}

fn match_feature_brand(name: const u8[:]) -> kui::BrandMark, bool {
    var a: i64 = 0;
    var b = name.len;
    while a < b && name[a] == ' ' { a += 1; }
    while b > a && name[b - 1] == ' ' { b -= 1; }
    let trimmed = name[a..b];
    var lower: u8[..64] = [];
    var i: i64 = 0;
    while i < trimmed.len && lower.len < 64 {
        let ch = trimmed[i];
        if ch >= 'A' && ch <= 'Z' { lower.push(ch + 32); } else { lower.push(ch); }
        i += 1;
    }
    if lower == "claude" || (lower.len >= 7 && lower[0..7] == "claude ") { return kui::BrandMark.Claude, true; }
    if lower == "openai" || (lower.len >= 4 && (lower[0..4] == "gpt-" || lower[0..4] == "gpt ")) { return kui::BrandMark.OpenAi, true; }
    if lower == "gemini" || (lower.len >= 7 && lower[0..7] == "gemini ") { return kui::BrandMark.Gemini, true; }
    if lower == "mistral" || (lower.len >= 8 && lower[0..8] == "mistral ") { return kui::BrandMark.Mistral, true; }
    if lower == "deepseek" || (lower.len >= 9 && lower[0..9] == "deepseek ") { return kui::BrandMark.DeepSeek, true; }
    if lower == "qwen" || (lower.len >= 5 && lower[0..5] == "qwen ") { return kui::BrandMark.Qwen, true; }
    return kui::BrandMark.Kense, false;
}

fn meter_status_icon(ui: kui_ui::Ui&, exhausted: bool, ink: kgpui::Hsla) -> kui_ui::El {
    var inner = kui_ui::div(ui)
        .size(12.0)
        .rounded_full()
        .border_1()
        .border_color(ink)
        .flex_col()
        .items_center()
        .justify_center();
    if exhausted {
        inner = inner
            .gap(1.0)
            .child(kui_ui::div(ui).w(1.0).h(3.0).rounded(0.5).bg(ink))
            .child(kui_ui::div(ui).w(1.0).h(1.0).rounded_full().bg(ink));
    } else {
        inner = inner.child(kui::glyph_icon(ui, kui::Glyph.Check, 8.0, ink));
    }
    kui_ui::div(ui).size(14.0).flex_none().flex_row().items_center().justify_center().child(inner)
}

fn panel_header_copy(st: const UpgradePrompt&, ui: const kui_ui::Ui&, pan: Panel) -> u8[..128], u8[..224] {
    var ttl: u8[..128] = [];
    var desc: u8[..224] = [];
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let unit: const u8[:] = if st.options.unit.len > 0 { st.options.unit } else { kui::tr(ui, "AI credits", "AI 点数") };
    let reset: const u8[:] = if st.options.resets_on.len > 0 { st.options.resets_on } else { kui::tr(ui, "Nov 1", "11 月 1 日") };
    if pan == Panel.Success {
        let t = str(kui::tr(ui, "You're on ", "已升级至 "), st.options.plan.name);
        let d = kui::tr(ui, "Your new limits are live. Pick up right where you left off.", "新额度已生效，可继续操作。");
        cpy128(ttl, t);
        cpy224(desc, d);
    } else {
        if st.options.has_title {
            cpy128(ttl, st.options.title);
        } else if st.options.used >= st.options.limit {
            let t = if is_zh {
                str("已用完全部 ", format_digits(st.options.limit), " ", unit)
            } else {
                str("You've used all ", format_digits(st.options.limit), " ", unit)
            };
            cpy128(ttl, t);
        } else {
            let t = if is_zh {
                str("已使用 ", format_digits(st.options.used), " ", unit)
            } else {
                str("You've used ", format_digits(st.options.used), " ", unit)
            };
            cpy128(ttl, t);
        }
        if st.options.has_description {
            cpy224(desc, st.options.description);
        } else {
            let d = if is_zh {
                str("免费", unit, "将于", reset, "恢复。升级后即可继续使用。")
            } else {
                str("Your free ", unit, " reset ", reset, ". Upgrade to keep going without the wait.")
            };
            cpy224(desc, d);
        }
    }
    return ttl, desc;
}

fn estimate_header_height(st: const UpgradePrompt&, ui: const kui_ui::Ui&, inner_w: f32) -> f32 {
    let t0, d0 = panel_header_copy(st, ui, Panel.Offer);
    let t1, d1 = panel_header_copy(st, ui, Panel.Success);
    let tw0 = kui_ui::measure_text_width(t0, 18.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
    let dw0 = kui_ui::measure_text_width(d0, 14.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
    let tw1 = kui_ui::measure_text_width(t1, 18.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
    let dw1 = kui_ui::measure_text_width(d1, 14.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
    let w = max(80.0, inner_w);
    let h0 = max(1.0, ceil(tw0 / w)) * 20.0 + 4.0 + max(2.0, ceil(dw0 / w)) * 20.0;
    let h1 = max(1.0, ceil(tw1 / w)) * 20.0 + 4.0 + max(2.0, ceil(dw1 / w)) * 20.0;
    max(64.0, max(h0, h1))
}

fn render(st: UpgradePrompt&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let now = kui_ui::now_secs();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark || ui.dark_mode;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;

    let card_id = kui_ui::eid_hash("upgrade-prompt");
    let primary_id = kui_ui::eid_hash("upgrade-primary");
    let later_id = kui_ui::eid_hash("upgrade-later");

    st.last_event = UpgradeEvent {};

    // Built-in 1.1s simulation timer when no host payment handler is configured
    if st.pending && !st.host_payment {
        if now - st.pending_started_at >= 1.10 {
            let _ = resolve_upgrade_ok(st, ui, rm);
        } else {
            ui.request_animation_frame();
        }
    }

    // Handle footer button clicks
    if !st.pending {
        if ui.was_clicked(primary_id) {
            if st.panel == Panel.Offer {
                let _ = start(st, now, rm);
                ui.request_animation_frame();
            } else if st.panel == Panel.Success {
                st.last_event = UpgradeEvent { kind: UpgradeEventKind.Continued, interval: st.interval, .. };
                if !st.host_payment {
                    show(st, Panel.Offer, ui, rm);
                }
            } else {
                show(st, Panel.Offer, ui, rm);
            }
        }
        if st.panel == Panel.Offer && ui.was_clicked(later_id) {
            show(st, Panel.Reminder, ui, rm);
            st.last_event = UpgradeEvent { kind: UpgradeEventKind.Dismissed, interval: st.interval, .. };
        }
    }

    // Compute responsive width, padding, stacking, and locked heights (invariant across panels!)
    let b = ui.bounds_of(card_id);
    let width = if b.size.width > 1.0 { min(b.size.width, ui.viewport_w) } else { min(440.0, ui.viewport_w) };
    let pad_y: f32 = if width < 420.0 { 20.0 } else { 24.0 };
    let pad_x: f32 = 20.0;
    let inner_w = max(1.0, width - 2.0 * pad_x - 2.0);
    let stacked = inner_w < 340.0;
    let header_h = estimate_header_height(st, ui, inner_w);
    let feat_h = (if stacked { 188.0 } else { 136.0 }) + ((st.options.plan.features.len - 3) as f32) * 28.0;
    let lim_h = max(0.0, (st.options.plan.limits.len as f32) * 36.0 - 8.0) + 30.0;
    let content_h = max(136.0, max(feat_h, lim_h));

    // Initial meter reveal fill (0 -> ratio over 0.5s)
    st.revealed = true;
    let limit = if st.panel == Panel.Success { st.options.plan.limit } else { st.options.limit };
    let ratio: f32 = if limit == 0 { 1.0 } else { min(1.0, (st.options.used as f64 / limit) as f32) };
    st.meter.duration(ratio, 0.5, rm);
    let meter_val, m_moving = st.meter.value(rm);
    if m_moving { ui.request_animation_frame(); }

    // Panel crossfade clock (0.16s enter, 0.10s leave)
    let panel_age, p_moving = st.panel_clock.time(0.16, rm);
    if p_moving { ui.request_animation_frame(); }
    let entering = if rm || st.previous_panel == st.panel { 1.0 } else { kui_ui::ease(kui_ui::clamp01(panel_age / 0.16)) };
    let travel: f32 = if rm || st.previous_panel == st.panel { 0.0 } else { 1.0 - entering };

    // Header (height locked!)
    let hdr_title, hdr_desc = panel_header_copy(st, ui, st.panel);
    let header = kui_ui::div(ui)
        .w_full()
        .h(header_h)
        .overflow_hidden()
        .flex_col()
        .gap(4.0)
        .relative()
        .top(2.0 * travel)
        .opacity(entering)
        .child(
            kui_ui::div(ui).id("upgrade-heading").role(kgpui::Role.Heading).child(
                kui_ui::text_el(ui, hdr_title).text_size(18.0).line_height(20.0).font_medium().text_color(p.ink)
            )
        )
        .child(
            kui_ui::div(ui).w_full().min_h(40.0).child(
                kui_ui::text_el(ui, hdr_desc).text_size(14.0).line_height(20.0).text_color(p.secondary)
            )
        );

    // Meter section (mt 20)
    let used = st.options.used;
    let exhausted = used >= limit;
    let amber = if dark { kui_ui::rgb(0xe9b65f) } else { kui_ui::rgb(0x995e1a) };
    let meter_fill_col = if exhausted {
        if dark { kui_ui::rgb(0xe9b65f) } else { kui_ui::rgb(0xb47728) }
    } else {
        p.secondary
    };
    let unit: const u8[:] = if st.options.unit.len > 0 { st.options.unit } else { kui::tr(ui, "AI credits", "AI 点数") };
    let meter_lbl = if exhausted {
        str(kui::tr(ui, "Limit reached", "已达到上限"))
    } else {
        let left = format_digits(limit - used);
        if is_zh { str("剩余 ", left, " ", unit) } else { str(left, " ", unit, " left") }
    };
    let meter_count = if is_zh {
        str(format_digits(used), " / ", format_digits(limit))
    } else {
        str(format_digits(used), " of ", format_digits(limit))
    };
    let st_ink = if exhausted { amber } else { p.success };

    var bar_track = kui_ui::div(ui)
        .id("upgrade-meter")
        .role(kgpui::Role.Meter)
        .aria_label(str(meter_lbl, " · ", meter_count))
        .w_full()
        .h(6.0)
        .rounded(3.0)
        .bg(p.ink.opacity(0.08))
        .overflow_hidden();
    let clamped_m = kui_ui::clamp01(meter_val);
    if clamped_m > 0.0 {
        bar_track = bar_track.child(kui_ui::div(ui).h_full().w_pct(clamped_m).rounded(3.0).bg(meter_fill_col));
    }

    let meter_sec = kui_ui::div(ui)
        .w_full()
        .mt(20.0)
        .flex_col()
        .gap(8.0)
        .child(
            kui_ui::div(ui).w_full().flex_row().items_center().justify_between().gap(8.0)
                .child(
                    kui_ui::div(ui).flex_row().items_center().gap(6.0).flex_1().min_w(0.0)
                        .child(meter_status_icon(ui, exhausted, st_ink))
                        .child(kui_ui::text_el(ui, meter_lbl).text_size(13.0).text_color(p.ink))
                )
                .child(kui_ui::text_el(ui, meter_count).text_size(12.5).text_color(p.faint).whitespace_nowrap())
        )
        .child(bar_track);

    // Panel body (height locked to content_h!)
    var body_inner = kui_ui::div(ui)
        .w_full()
        .h(content_h)
        .overflow_hidden()
        .flex_col()
        .gap(12.0)
        .relative()
        .top(4.0 * travel)
        .opacity(entering);

    if st.panel == Panel.Offer {
        // Render composed BillingToggle & AnimatedCounter
        st.billing.monthly_label = kui::tr(ui, "Monthly", "月付");
        st.billing.yearly_label = kui::tr(ui, "Yearly", "年付");
        st.billing.label_str = kui::tr(ui, "Billing interval", "计费周期");
        st.billing.set_disabled(st.pending);
        let bt_el, bt_changed = st.billing.render(ui);
        if bt_changed {
            let next_p = from_toggle_period(st.billing.period());
            if next_p != st.interval {
                if st.options.has_controlled_interval {
                    st.billing.set_period(to_toggle_period(st.interval));
                } else {
                    set_interval(st, next_p);
                }
                st.last_event = UpgradeEvent { kind: UpgradeEventKind.IntervalChanged, interval: next_p, .. };
            }
        }

        let price_el = st.price.render(ui);
        let yr_total = st.options.plan.yearly_per_month * 12;
        let recurring = if st.interval == BillingPeriod.Yearly {
            if is_zh {
                str("每年支付 ", format_money_plan(st.options.plan, yr_total), " · 可随时取消")
            } else {
                str(format_money_plan(st.options.plan, yr_total), " billed yearly · Cancel anytime")
            }
        } else {
            str(kui::tr(ui, "Billed monthly · Cancel anytime", "按月付费 · 可随时取消"))
        };

        let price_col = kui_ui::div(ui)
            .id("upgrade-price")
            .role(kgpui::Role.Group)
            .flex_1()
            .min_w(0.0)
            .flex_col()
            .gap(2.0)
            .child(
                kui_ui::div(ui).flex_row().items_end().gap(4.0)
                    .child(price_el)
                    .child(kui_ui::text_el(ui, kui::tr(ui, "/ month", "/ 月")).text_size(13.0).text_color(p.faint).whitespace_nowrap())
            )
            .child(
                kui_ui::div(ui).id("upgrade-recurring").w_full().child(
                    kui_ui::text_el(ui, recurring).text_size(11.0).line_height(18.0).text_color(p.faint).truncate()
                )
            );

        var price_row = kui_ui::div(ui).w_full().gap(8.0);
        if stacked {
            price_row = price_row.flex_col().items_start().child(price_col).child(bt_el);
        } else {
            price_row = price_row.flex_row().items_center().justify_between().child(price_col).child(bt_el);
        }
        body_inner = body_inner.child(price_row);

        // Features with dynamic " and " brand-mark extraction
        var fi: i64 = 0;
        while fi < st.options.plan.features.len {
            let feat = st.options.plan.features[fi];
            var frow = kui_ui::div(ui)
                .w_full()
                .h(20.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .when(fi > 0) { it.mt(-4.0) }
                .child(kui::glyph_icon(ui, kui::Glyph.Check, 14.0, p.secondary));

            // Split feature.label by " and " to dynamically insert brand marks (14px)
            let lbl = feat.label;
            let sep = " and ";
            var pos: i64 = 0;
            while pos <= lbl.len {
                var sep_at = lbl.len;
                var k = pos;
                while k + sep.len <= lbl.len {
                    if lbl[k..(k + sep.len)] == sep { sep_at = k; break; }
                    k += 1;
                }
                let seg = lbl[pos..sep_at];
                let bm, has_bm = match_feature_brand(seg);
                if has_bm {
                    frow = frow.child(kui::brand_mark_el(ui, bm, 14.0, p.ink));
                }
                if sep_at >= lbl.len { break; }
                pos = sep_at + sep.len;
            }

            frow = frow.child(kui_ui::text_el(ui, feat.label).flex_1().min_w(0.0).text_size(13.5).text_color(p.ink).truncate());
            body_inner = body_inner.child(frow);
            fi += 1;
        }
    } else if st.panel == Panel.Success {
        var lims = kui_ui::div(ui).w_full().flex_col();
        var li: i64 = 0;
        while li < st.options.plan.limits.len {
            let l = st.options.plan.limits[li];
            var lrow = kui_ui::div(ui)
                .w_full()
                .min_h(if li == 0 { 28.0 } else { 36.0 })
                .flex_row()
                .items_center()
                .justify_between()
                .gap(10.0)
                .child(kui_ui::text_el(ui, l.label).text_size(13.0).text_color(p.secondary))
                .child(kui_ui::text_el(ui, l.value).min_w(0.0).text_size(13.0).text_color(p.ink).truncate());
            if li > 0 { lrow = lrow.border_t_1().border_color(p.line.opacity(0.65)); }
            lims = lims.child(lrow);
            li += 1;
        }
        let amt = if st.has_receipt { st.receipt.amount } else { 0 };
        let rec_note = if !st.host_payment {
            if is_zh {
                str("本次仅为模拟，未扣款。账单金额 ", format_money_plan(st.options.plan, amt), "。")
            } else {
                str(format_money_plan(st.options.plan, amt), " today. Simulation only, no charge.")
            }
        } else {
            if is_zh {
                str("今日扣费 ", format_money_plan(st.options.plan, amt), "。")
            } else {
                str(format_money_plan(st.options.plan, amt), " billed today.")
            }
        };
        body_inner = body_inner
            .child(lims)
            .child(kui_ui::text_el(ui, rec_note).text_size(12.0).line_height(18.0).text_color(p.faint));
    } else {
        let reset: const u8[:] = if st.options.resets_on.len > 0 { st.options.resets_on } else { kui::tr(ui, "Nov 1", "11 月 1 日") };
        let rem_title = if is_zh { str("将在", reset, "提醒你") } else { str("We'll remind you ", reset) };
        body_inner = body_inner.child(
            kui_ui::div(ui).w_full().pt(24.0).flex_row().items_start().gap(10.0)
                .child(kui::glyph_icon(ui, kui::Glyph.Bell, 18.0, p.secondary))
                .child(
                    kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(4.0)
                        .child(kui_ui::text_el(ui, rem_title).text_size(14.0).font_medium().text_color(p.ink))
                        .child(kui_ui::text_el(ui, kui::tr(
                            ui,
                            "Your credits reset then, and your work stays here. You can upgrade whenever you need more.",
                            "额度恢复后即可继续使用，已有内容会保留。需要更多额度时，可以随时回来。",
                        )).text_size(14.0).line_height(20.0).text_color(p.secondary))
                )
        );
    }

    // Fixed h(24) status row above buttons (keeps card height locked on error/pending!)
    var status_el = kui_ui::div(ui)
        .id("upgrade-status")
        .role(kgpui::Role.Status)
        .w_full()
        .h(24.0)
        .flex_row()
        .items_center();
    if st.has_error && st.error.len > 0 {
        status_el = status_el.child(kui_ui::text_el(ui, st.error).text_size(12.0).text_color(p.danger).truncate());
    } else if st.pending {
        let pend_msg = if !st.host_payment {
            kui::tr(ui, "Simulating upgrade…", "正在模拟升级…")
        } else {
            kui::tr(ui, "Upgrade in progress…", "升级进行中…")
        };
        status_el = status_el.child(kui_ui::text_el(ui, pend_msg).text_size(12.0).text_color(p.secondary).truncate());
    }

    // Footer buttons (h 44, Tone::Primary / Tone::Surface)
    let main_lbl = if st.pending {
        str(kui::tr(ui, "Upgrading", "正在升级"))
    } else if st.panel == Panel.Offer && st.has_error {
        str(kui::tr(ui, "Try again", "重试"))
    } else if st.panel == Panel.Success {
        str(kui::tr(ui, "Continue", "继续"))
    } else if st.panel == Panel.Reminder {
        if is_zh { str("再次查看 ", st.options.plan.name) } else { str("See ", st.options.plan.name, " again") }
    } else {
        str(kui::tr(ui, "Upgrade to ", "升级至 "), st.options.plan.name)
    };

    let is_prim = st.panel != Panel.Reminder;
    var main_btn = kui_ui::div(ui)
        .id_u64(primary_id)
        .role(kgpui::Role.Button)
        .aria_label(main_lbl)
        .tab_index(0)
        .flex_1()
        .min_w(0.0)
        .h(44.0)
        .px_pad(8.0)
        .rounded(rad)
        .bg(if is_prim { p.bright } else { p.panel })
        .border_1()
        .border_color(if is_prim { kgpui::transparent_black() } else { p.line })
        .when(!st.pending) {
            it.hover_bg(if is_prim { kui::primary_hover(p, 0.1) } else { p.hover }).cursor_pointer()
        }
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .gap(8.0);

    if st.pending {
        let sp_age, sp_moving = st.spinner_clock.time(100.0, rm);
        if sp_moving && !rm { ui.request_animation_frame(); }
        let sp_phase: f32 = if rm { 0.0 } else { sp_age };
        main_btn = main_btn.child(kui::glyph_spinner(ui, 14.0, sp_phase, p.inverse));
    }
    main_btn = main_btn.child(kui_ui::text_el(ui, main_lbl).text_size(14.0).font_medium().text_color(if is_prim { p.inverse } else { p.ink }).truncate());

    var btn_row = kui_ui::div(ui).w_full().flex_row().items_center().gap(8.0);
    if st.panel == Panel.Offer {
        let later_lbl = kui::tr(ui, "Maybe later", "稍后再说");
        btn_row = btn_row.child(
            kui_ui::div(ui)
                .id_u64(later_id)
                .role(kgpui::Role.Button)
                .aria_label(later_lbl)
                .tab_index(if st.pending { -1 } else { 0 })
                .h(44.0)
                .px_pad(16.0)
                .rounded(rad)
                .bg(p.panel)
                .border_1()
                .border_color(p.line)
                .when(!st.pending) { it.hover_bg(p.hover).cursor_pointer().focus_ring(p.focus) }
                .when(st.pending) { it.opacity(0.5) }
                .flex_row()
                .items_center()
                .justify_center()
                .flex_none()
                .child(kui_ui::text_el(ui, later_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
        );
    }
    btn_row = btn_row.child(main_btn);

    kui_ui::div(ui)
        .id_u64(card_id)
        .role(kgpui::Role.Region)
        .aria_label(hdr_title)
        .w_full()
        .max_w(440.0)
        .px_pad(pad_x)
        .py_pad(pad_y)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .child(header)
        .child(meter_sec)
        .child(
            kui_ui::div(ui)
                .w_full()
                .mt(20.0)
                .pt(20.0)
                .border_t_1()
                .border_color(p.line.opacity(0.65))
                .flex_col()
                .child(body_inner)
                .child(status_el)
                .child(btn_row)
        )
}

var preview_states: UpgradePrompt[24] = [UpgradePrompt {}; 24];

fn build_demo_upgrade(ui: const kui_ui::Ui&, is_zh: bool) -> UpgradePrompt {
    var plan = upgrade_plan_new("Pro", 2000, 1600, 2000, "USD");
    plan.features.push(upgrade_feature_new("credits", kui::tr(ui, "2,000 AI credits a month", "每月 2,000 AI 点数")));
    plan.features.push(upgrade_feature_new("models", "Claude Opus 5.5 and GPT-6.1 Sol"));
    plan.features.push(upgrade_feature_new("queue", kui::tr(ui, "Priority queue with no daily caps", "优先队列，无每日上限")));
    plan.limits.push(upgrade_limit_new(kui::tr(ui, "AI credits", "AI 点数"), kui::tr(ui, "2,000 a month", "每月 2,000")));
    plan.limits.push(upgrade_limit_new(kui::tr(ui, "Models", "模型"), kui::tr(ui, "Advanced models", "高级模型")));
    plan.limits.push(upgrade_limit_new(kui::tr(ui, "Queue", "队列"), kui::tr(ui, "Priority", "优先")));

    var opts = UpgradePromptOptions {
        used: 50,
        limit: 50,
        plan: plan,
        default_interval: BillingPeriod.Yearly,
        ..
    };
    cpy48(opts.unit, kui::tr(ui, "AI credits", "AI 点数"));
    cpy48(opts.resets_on, kui::tr(ui, "Nov 1", "11 月 1 日"));

    var st = new(opts);
    st.demo_zh = is_zh;
    st
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let g_demo .= preview_states[ui.preview_slot];
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    if kui_ui::begin_demo(ui, "demo:upgrade_prompt:session") || g_demo.demo_zh != is_zh {
        g_demo = build_demo_upgrade(ui, is_zh);
    }
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let card = render(g_demo, ui);
    kui_ui::div(ui)
        .w_full()
        .p(if ui.viewport_w < 540.0 { 8.0 } else { 16.0 })
        .bg(p.stage)
        .rounded(rad)
        .flex_col()
        .items_center()
        .child(card)
}
