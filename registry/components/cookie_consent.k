// CookieConsent — Host-managed privacy consent banner, reopenable preferences panel with arbitrary categories,
// smooth fold-out close, Escape discard, and browser preview.
// Source-to-source pure-K port of KUI registry/src/components/cookie_consent.rs & extra_story/inputs.rs.

namespace kui_cookie_consent;

import std;
import math;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import components.switch;

struct ConsentCategory {
    id: const u8[:],
    label: const u8[:],
    description: const u8[:] = "",
    required: bool = false,
    default_enabled: bool = false,
}

fn category(
    id: const u8[:],
    label: const u8[:],
    description: const u8[:] = "",
    required: bool = false,
    default_enabled: bool = false,
) -> ConsentCategory {
    ConsentCategory {
        id: id,
        label: label,
        description: description,
        required: required,
        default_enabled: default_enabled,
    }
}

fn with_description(cat: ConsentCategory, desc: const u8[:]) -> ConsentCategory {
    ConsentCategory { description: desc, ..cat }
}

fn with_required(cat: ConsentCategory, req: bool) -> ConsentCategory {
    ConsentCategory { required: req, ..cat }
}

fn with_default_enabled(cat: ConsentCategory, def: bool) -> ConsentCategory {
    ConsentCategory { default_enabled: def, ..cat }
}

struct ConsentChoice {
    id: u8[..48] = [],
    enabled: bool = false,
}

enum ConsentPanel {
    Banner,
    Preferences,
    Closed,
}

struct ConsentSlot {
    draft: bool = false,
    saved: bool = false,
}

struct CookieConsent {
    id_str: const u8[:],
    panel: ConsentPanel = ConsentPanel.Banner,
    decided: bool = false,
    has_saved: bool = false,
    closing: bool = false,
    close_started_s: f64 = -1.0,
    close_epoch: i64 = 0,
    reveal_pending: bool = false,
    slots: ConsentSlot[>..] = [],
}

fn new(id: const u8[:] = "cookie-consent") -> CookieConsent {
    CookieConsent {
        id_str: id,
        panel: ConsentPanel.Banner,
        decided: false,
        has_saved: false,
        closing: false,
        close_started_s: -1.0,
        close_epoch: 0,
        reveal_pending: false,
        slots: [],
    }
}

fn ensure_categories(c: CookieConsent&, categories: const ConsentCategory[:]) {
    if c.slots.len != categories.len {
        var next_slots: ConsentSlot[>..] = [];
        var i: i64 = 0;
        while i < categories.len {
            let cat = categories[i];
            let def_v = cat.required || cat.default_enabled;
            let dv = if i < c.slots.len { (cat.required || c.slots[i].draft) } else { def_v };
            let sv = if i < c.slots.len { (cat.required || c.slots[i].saved) } else { def_v };
            next_slots.push(ConsentSlot { draft: dv, saved: sv });
            i += 1;
        }
        c.slots.resize(next_slots.len, ConsentSlot {});
        i = 0;
        while i < next_slots.len {
            c.slots[i] = next_slots[i];
            i += 1;
        }
    } else {
        var i: i64 = 0;
        while i < categories.len {
            if categories[i].required {
                c.slots[i].draft = true;
                c.slots[i].saved = true;
            }
            i += 1;
        }
    }
}

fn is_decided(c: const CookieConsent&) -> bool {
    c.decided
}

fn choices(c: const CookieConsent&, categories: const ConsentCategory[:]) -> ConsentChoice[>..] {
    var out: ConsentChoice[>..] = [];
    var i: i64 = 0;
    while i < categories.len {
        let cat = categories[i];
        var id_buf: u8[..48] = [];
        let n = min(cat.id.len, 48);
        if n > 0 { id_buf.append(cat.id[0..n]); }
        let en = cat.required || (if i < c.slots.len { c.slots[i].draft } else { cat.default_enabled });
        out.push(ConsentChoice { id: id_buf, enabled: en });
        i += 1;
    }
    out
}

fn restore(c: CookieConsent&, categories: const ConsentCategory[:], restored: const ConsentChoice[:]) {
    c.ensure_categories(categories);
    var i: i64 = 0;
    while i < categories.len {
        let cat = categories[i];
        var en = cat.required || cat.default_enabled;
        var j: i64 = 0;
        while j < restored.len {
            if restored[j].id[0..restored[j].id.len] == cat.id {
                en = cat.required || restored[j].enabled;
                break;
            }
            j += 1;
        }
        c.slots[i].draft = en;
        c.slots[i].saved = en;
        i += 1;
    }
    c.has_saved = true;
    c.decided = true;
    c.closing = false;
    c.panel = ConsentPanel.Closed;
}

fn open_preferences(c: CookieConsent&) {
    c.closing = false;
    c.close_epoch += 1;
    c.panel = ConsentPanel.Preferences;
    c.reveal_pending = true;
}

fn close_preferences(c: CookieConsent&, categories: const ConsentCategory[:]) {
    if c.panel != ConsentPanel.Preferences { return; }
    c.ensure_categories(categories);
    var i: i64 = 0;
    while i < categories.len {
        let cat = categories[i];
        c.slots[i].draft = cat.required || (if c.has_saved { c.slots[i].saved } else { cat.default_enabled });
        i += 1;
    }
    c.closing = false;
    c.panel = if c.has_saved { ConsentPanel.Closed } else { ConsentPanel.Banner };
}

fn reset(c: CookieConsent&) {
    c.panel = ConsentPanel.Banner;
    c.decided = false;
    c.has_saved = false;
    c.closing = false;
    c.close_epoch += 1;
    c.slots.resize(0);
    c.reveal_pending = true;
}

fn commit_choices(c: CookieConsent&, categories: const ConsentCategory[:], override_val: i64, rm: bool, now_s: f64) {
    c.ensure_categories(categories);
    var i: i64 = 0;
    while i < categories.len {
        let cat = categories[i];
        if override_val == 1 {
            c.slots[i].draft = true;
        } else if override_val == 0 {
            c.slots[i].draft = cat.required;
        } else if cat.required {
            c.slots[i].draft = true;
        }
        c.slots[i].saved = c.slots[i].draft;
        i += 1;
    }
    c.has_saved = true;
    c.decided = true;
    c.close_epoch += 1;
    if rm {
        c.closing = false;
        c.panel = ConsentPanel.Closed;
    } else {
        c.closing = true;
        c.close_started_s = now_s;
    }
}

fn consent_button(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    primary: bool,
    outlined: bool,
    p: kui::Paint,
    r: f32,
) -> kui_ui::El {
    var btn = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .flex_none().h(36.0).px_pad(12.0).rounded(r)
        .flex_row().items_center().justify_center()
        .cursor_pointer().focus_ring(p.focus);

    if primary {
        btn = btn.bg(p.bright).hover_bg(kui::primary_hover(p, 0.12));
    } else if outlined {
        btn = btn.hover_bg(p.hover).border_1().border_color(p.line);
    } else {
        btn = btn.hover_bg(p.hover);
    }

    btn.child(
        kui_ui::text_el(ui, label)
            .text_size(14.0).font_medium()
            .text_color(if primary { p.inverse } else { p.ink })
            .whitespace_nowrap()
    )
}

fn render(c: CookieConsent&, ui: kui_ui::Ui&, categories: const ConsentCategory[:]) -> kui_ui::El, bool {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now_s = kui_ui::now_secs();

    c.ensure_categories(categories);

    let base = kui_ui::eid_hash(c.id_str);
    let btn_primary = kui_ui::eid_child(base, "primary");
    let btn_reject = kui_ui::eid_child(base, "reject");
    let btn_accept_all = kui_ui::eid_child(base, "accept-all");
    let btn_settings = kui_ui::eid_child(base, "settings");
    let btn_close = kui_ui::eid_child(base, "close");
    let btn_reopen = kui_ui::eid_child(base, "reopen");

    var changed = false;
    var reveal_reset = c.reveal_pending;
    c.reveal_pending = false;

    // Advance fold-out commit timer (380ms matching cookie_consent.rs)
    if c.closing {
        if rm || (now_s - c.close_started_s) >= 0.38 {
            c.closing = false;
            c.panel = ConsentPanel.Closed;
        } else {
            ui.request_animation_frame();
        }
    }

    if c.panel == ConsentPanel.Closed {
        if ui.was_clicked(btn_reopen) {
            c.open_preferences();
            reveal_reset = true;
            ui.set_focus(base, ui.was_clicked_keyboard(btn_reopen));
        }
    } else if !c.closing {
        if c.panel == ConsentPanel.Banner {
            if ui.was_clicked(btn_primary) {
                c.commit_choices(categories, 1, rm, now_s);
                ui.set_focus(base, ui.was_clicked_keyboard(btn_primary));
                changed = true;
            } else if ui.was_clicked(btn_reject) {
                c.commit_choices(categories, 0, rm, now_s);
                ui.set_focus(base, ui.was_clicked_keyboard(btn_reject));
                changed = true;
            } else if ui.was_clicked(btn_settings) {
                c.open_preferences();
                reveal_reset = true;
                ui.set_focus(base, ui.was_clicked_keyboard(btn_settings));
            }
        } else {
            if ui.key_pressed_named("Escape") || ui.was_clicked(btn_close) {
                let from_kb = ui.key_pressed_named("Escape") || ui.was_clicked_keyboard(btn_close);
                c.close_preferences(categories);
                ui.set_focus(base, from_kb);
            } else if ui.was_clicked(btn_primary) {
                c.commit_choices(categories, -1, rm, now_s);
                ui.set_focus(base, ui.was_clicked_keyboard(btn_primary));
                changed = true;
            } else if ui.was_clicked(btn_reject) {
                c.commit_choices(categories, 0, rm, now_s);
                ui.set_focus(base, ui.was_clicked_keyboard(btn_reject));
                changed = true;
            } else if ui.was_clicked(btn_accept_all) {
                c.commit_choices(categories, 1, rm, now_s);
                ui.set_focus(base, ui.was_clicked_keyboard(btn_accept_all));
                changed = true;
            }
        }
    }

    let is_prefs = c.panel == ConsentPanel.Preferences;
    let is_closed = c.panel == ConsentPanel.Closed;
    let folding_out = is_closed || c.closing;

    var shape_t: f32 = if is_prefs { 1.0 } else { 0.0 };
    var fold_t: f32 = if folding_out { 0.0 } else { 1.0 };
    var reveal_t: f32 = 1.0;
    var anim = false;

    {
        let st .= ui.state_of(base);
        if !st.initialized {
            st.initialized = true;
            st.primary_slide.reset(shape_t);
            st.secondary_slide.reset(fold_t);
            st.hover_slide.reset(1.0);
        }
        if reveal_reset {
            st.hover_slide.reset(0.0);
        }
        st.primary_slide.duration(if is_prefs { 1.0 } else { 0.0 }, if folding_out { 0.38 } else { 0.46 }, rm);
        st.secondary_slide.duration(if folding_out { 0.0 } else { 1.0 }, if folding_out { 0.38 } else { 0.46 }, rm);
        st.hover_slide.duration(1.0, 0.22, rm);
        let sv, sa = st.primary_slide.value(rm);
        let fv, fa = st.secondary_slide.value(rm);
        let rv, ra = st.hover_slide.value(rm);
        shape_t = kui_ui::clamp01(sv);
        fold_t = kui_ui::clamp01(fv);
        reveal_t = kui_ui::clamp01(rv);
        if sa || fa || ra { anim = true; }
    }
    if (anim || c.closing) && !rm { ui.request_animation_frame(); }

    let max_avail_w = max(44.0, ui.viewport_w - 24.0);
    let target_w: f32 = min(max_avail_w, 44.0 + (616.0 - shape_t * 240.0) * fold_t);

    if is_closed {
        let reopen_lbl = kui::tr(ui, "Cookie settings", "Cookie 设置");
        let reopen_btn = kui_ui::div(ui)
            .id_u64(btn_reopen)
            .role(kgpui::Role.Button)
            .aria_label(reopen_lbl)
            .tab_index(0)
            .size(44.0).rounded(22.0)
            .bg(p.panel).hover_bg(p.hover)
            .border_1().border_color(p.line)
            .flex_row().items_center().justify_center()
            .cursor_pointer().focus_ring(p.focus)
            .child(kui::glyph_icon(ui, kui::Glyph.Settings, 18.0, p.ink));
        return kui_ui::div(ui).id_u64(base).w(max(44.0, target_w)).max_w(max_avail_w).flex_none().child(reopen_btn), changed;
    }

    let heading: const u8[:] = if is_prefs {
        kui::tr(ui, "Cookie preferences", "Cookie 偏好设置")
    } else {
        kui::tr(ui, "Your privacy", "隐私设置")
    };
    let body = kui::tr(
        ui,
        "Choose how optional cookies are used. Essential cookies are always enabled.",
        "请选择可选 Cookie 的使用方式。必要 Cookie 始终启用。",
    );

    var header = kui_ui::div(ui)
        .w_full().flex_row().items_center().justify_between().gap(8.0)
        .child(kui_ui::text_el(ui, heading).text_size(15.0).font_medium().text_color(p.ink));

    if is_prefs {
        let close_lbl = kui::tr(ui, "Close preferences", "关闭偏好设置");
        header = header.child(
            kui_ui::div(ui)
                .id_u64(btn_close)
                .role(kgpui::Role.Button)
                .aria_label(close_lbl)
                .tab_index(0)
                .flex_none().size(32.0).rounded(r).hover_bg(p.hover)
                .flex_row().items_center().justify_center()
                .cursor_pointer().focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Close, 15.0, p.secondary))
        );
    }

    let pad_y: f32 = if is_prefs { 18.0 } else { 10.0 };
    let pad_r: f32 = if is_prefs { 18.0 } else { 10.0 };
    var card = kui_ui::div(ui)
        .w_full().flex_col().gap(if is_prefs { 12.0 } else { 16.0 })
        .pt(pad_y).pr(pad_r).pb(pad_y).pl(18.0)
        .rounded(r).bg(p.panel).border_1().border_color(p.line)
        .opacity(reveal_t)
        .child(header)
        .child(kui_ui::text_el(ui, body).text_size(13.0).line_height(19.0).text_color(p.secondary));

    if is_prefs {
        var list = kui_ui::div(ui).w_full().max_h(300.0).overflow_y_scroll().flex_col();
        var i: i64 = 0;
        while i < categories.len {
            let cat = categories[i];
            var text_col = kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(2.0)
                .child(kui_ui::text_el(ui, cat.label).text_size(14.0).font_medium().text_color(p.ink));
            if cat.description.len > 0 {
                text_col = text_col.child(
                    kui_ui::text_el(ui, cat.description).text_size(12.0).text_color(p.faint)
                );
            }

            var row = kui_ui::div(ui)
                .w_full().py_pad(10.0).px_pad(6.0)
                .flex_row().items_center().justify_between().gap(16.0);
            if i > 0 {
                row = row.border_t_1().border_color(p.line);
            }
            row = row.child(text_col);

            if cat.required {
                row = row.child(
                    kui_ui::text_el(ui, kui::tr(ui, "Always on", "始终启用"))
                        .text_size(12.0).text_color(p.faint).whitespace_nowrap()
                );
            } else {
                let checked_val = c.slots[i].draft;
                let sw_id = str(c.id_str, ":cat:", i);
                var sw = kui_switch::new(sw_id, "", checked_val);
                let sw_el, sw_toggled = sw.render(ui);
                if sw_toggled && !c.closing {
                    c.slots[i].draft = sw.is_checked();
                }
                row = row.child(sw_el);
            }
            list = list.child(row);
            i += 1;
        }
        card = card.child(list);
    }

    let primary_lbl: const u8[:] = if is_prefs {
        kui::tr(ui, "Save choices", "保存选择")
    } else {
        kui::tr(ui, "Accept all", "全部接受")
    };
    let reject_lbl = kui::tr(ui, "Reject optional", "拒绝可选项");

    var actions = kui_ui::div(ui)
        .w_full().flex_row().flex_wrap().items_center().gap(6.0);
    if is_prefs {
        actions = actions.pt(8.0).border_t_1().border_color(p.line);
    }
    actions = actions
        .child(consent_button(ui, btn_primary, primary_lbl, true, false, p, r))
        .child(consent_button(ui, btn_reject, reject_lbl, false, true, p, r));

    if is_prefs {
        actions = actions.child(
            consent_button(ui, btn_accept_all, kui::tr(ui, "Accept all", "全部接受"), false, true, p, r)
        );
    } else {
        actions = actions.child(
            consent_button(ui, btn_settings, kui::tr(ui, "Customize", "自定义"), false, false, p, r)
        );
    }

    card = card.child(actions);

    let height_limit: f32 = if is_prefs {
        220.0 + shape_t * (categories.len * 70.0 + 120.0)
    } else {
        300.0
    };
    var root = kui_ui::div(ui)
        .id_u64(base)
        .w(max(44.0, target_w)).max_w(max_avail_w)
        .overflow_hidden()
        .child(card);
    if c.closing || fold_t < 0.999 {
        root = root.max_h(max(44.0, height_limit * fold_t));
    }

    return root, changed;
}

var g_cookie_demo: CookieConsent = CookieConsent { id_str: "cookie-consent", .. };

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let sid = kui_ui::eid_hash("demo:cookie-consent");
    let reset_id = kui_ui::eid_child(sid, "reset");

    let cats: ConsentCategory[3] = [
        category(
            "essential",
            kui::tr(ui, "Essential", "必要"),
            kui::tr(ui, "Needed for basic site functions", "网站基础功能所需"),
            true,
            true,
        ),
        category(
            "analytics",
            kui::tr(ui, "Analytics", "分析"),
            kui::tr(ui, "Help improve the experience", "帮助改善使用体验"),
            false,
            false,
        ),
        category(
            "personalization",
            kui::tr(ui, "Personalization", "个性化"),
            "",
            false,
            false,
        ),
    ];

    if ui.begin_demo("demo:cookie-consent", false) {
        g_cookie_demo = new("cookie-consent");
        g_cookie_demo.ensure_categories(cats);
    }

    if g_cookie_demo.decided && ui.was_clicked(reset_id) {
        g_cookie_demo.reset();
        g_cookie_demo.ensure_categories(cats);
    }

    let consent_el, _ = g_cookie_demo.render(ui, cats);
    let show_reset = g_cookie_demo.decided && !g_cookie_demo.closing;

    var dots = kui_ui::div(ui).flex_row().items_center().gap(6.0);
    for _ in 0..3 {
        dots = dots.child(kui_ui::div(ui).size(7.0).rounded_full().bg(p.line));
    }

    let browser_bar = kui_ui::div(ui)
        .w_full().h(36.0).px_pad(14.0)
        .border_b_1().border_color(p.line).bg(p.panel)
        .flex_row().items_center().justify_between()
        .child(dots)
        .child(
            kui_ui::div(ui).px_pad(12.0).py_pad(2.0).rounded_full().bg(p.stage.opacity(0.75))
                .child(kui_ui::text_el(ui, "kense.dev").text_size(11.0).text_color(p.faint))
        )
        .child(kui_ui::div(ui).w(33.0));

    let page_skeleton = kui_ui::div(ui)
        .w_full().p(20.0).flex_col().gap(14.0)
        .child(kui_ui::div(ui).w(110.0).h(10.0).rounded(4.0).bg(p.ink.opacity(0.08)))
        .child(kui_ui::div(ui).w_full().max_w(280.0).h(18.0).rounded(4.0).bg(p.ink.opacity(0.12)))
        .child(kui_ui::div(ui).w_full().max_w(380.0).h(10.0).rounded(4.0).bg(p.ink.opacity(0.06)))
        .child(
            kui_ui::div(ui).pt(4.0).w_full().flex_row().gap(12.0)
                .child(
                    kui_ui::div(ui).flex_1().h(68.0).rounded(r)
                        .border_1().border_color(p.line.opacity(0.7))
                        .bg(p.panel.opacity(0.65))
                )
                .child(
                    kui_ui::div(ui).flex_1().h(68.0).rounded(r)
                        .border_1().border_color(p.line.opacity(0.7))
                        .bg(p.panel.opacity(0.65))
                )
        );

    var dock = kui_ui::div(ui)
        .w_full().p(12.0)
        .flex_row().flex_wrap().items_end().justify_between().gap(8.0)
        .child(consent_el);

    if show_reset {
        let reset_lbl = kui::tr(ui, "Reset banner", "重置横幅");
        dock = dock.child(
            kui_ui::div(ui)
                .id_u64(reset_id)
                .role(kgpui::Role.Button)
                .aria_label(reset_lbl)
                .tab_index(0)
                .flex_none().h(30.0).px_pad(10.0).rounded(r)
                .hover_bg(p.hover)
                .flex_row().items_center().justify_center()
                .cursor_pointer().focus_ring(p.focus)
                .child(kui_ui::text_el(ui, reset_lbl).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
        );
    }

    kui_ui::div(ui)
        .w_full().max_w(580.0).min_h(400.0)
        .rounded(r).border_1().border_color(p.line)
        .bg(p.panel.blend(p.stage.opacity(0.45)))
        .overflow_hidden()
        .flex_col().justify_between()
        .child(kui_ui::div(ui).w_full().flex_col().child(browser_bar).child(page_skeleton))
        .child(dock)
}
