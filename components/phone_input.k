// PhoneInput — International phone entry with 49 country flags, searchable country/calling-code picker, and live validation.
// Source-to-source pure-K translation of KUI registry/src/components/phone_input.rs and apps/story/src/family_story/forms.rs.

namespace kui_phone_input;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.form_chrome;
import primitives.editor;
import primitives.glyph;
import primitives.phone_flags;

let ROW_HEIGHT: f32 = 36.0;
let ROW_GAP: f32 = 2.0;
let LIST_HEIGHT: f32 = 280.0;

struct CountryEntry {
    iso: const u8[:],
    en: const u8[:],
    zh: const u8[:],
    dial: const u8[:],
    sample: const u8[:],
}

struct PhoneValue {
    country: const u8[:],
    national: u8[..32] = [],
    international: u8[..40] = [],
    possible: bool = false,
}

struct PhoneInput {
    id_str: const u8[:],
    label: const u8[:] = "",
    country: i64 = 0,
    edit: kui::Editor = kui::Editor { id: 0, .. },
    query: kui::Editor = kui::Editor { id: 0, .. },
    open: bool = false,
    active: i64 = 0,
    reveal_active: bool = false,
    clearing_search: bool = false,
    direction: f32 = 1.0,
    reveal: kui::FormReveal = kui::FormReveal {},
    indicator: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    dial: kui::RollingValue = kui::RollingValue {},
}

fn country_count() -> i64 { 49 }

fn country_at(i: i64) -> CountryEntry {
    match i {
        0 => CountryEntry { iso: "AR", en: "Argentina", zh: "阿根廷", dial: "+54", sample: "11 2345-6789" },
        1 => CountryEntry { iso: "AU", en: "Australia", zh: "澳大利亚", dial: "+61", sample: "412 345 678" },
        2 => CountryEntry { iso: "AT", en: "Austria", zh: "奥地利", dial: "+43", sample: "664 1234567" },
        3 => CountryEntry { iso: "BE", en: "Belgium", zh: "比利时", dial: "+32", sample: "470 12 34 56" },
        4 => CountryEntry { iso: "BR", en: "Brazil", zh: "巴西", dial: "+55", sample: "(11) 96123-4567" },
        5 => CountryEntry { iso: "CA", en: "Canada", zh: "加拿大", dial: "+1", sample: "(506) 555-0123" },
        6 => CountryEntry { iso: "CL", en: "Chile", zh: "智利", dial: "+56", sample: "2 2123 4567" },
        7 => CountryEntry { iso: "CN", en: "China", zh: "中国", dial: "+86", sample: "131 2345 6789" },
        8 => CountryEntry { iso: "CO", en: "Colombia", zh: "哥伦比亚", dial: "+57", sample: "321 123 4567" },
        9 => CountryEntry { iso: "CZ", en: "Czechia", zh: "捷克", dial: "+420", sample: "601 123 456" },
        10 => CountryEntry { iso: "DK", en: "Denmark", zh: "丹麦", dial: "+45", sample: "32 12 34 56" },
        11 => CountryEntry { iso: "EG", en: "Egypt", zh: "埃及", dial: "+20", sample: "100 123 4567" },
        12 => CountryEntry { iso: "FI", en: "Finland", zh: "芬兰", dial: "+358", sample: "41 234 5678" },
        13 => CountryEntry { iso: "FR", en: "France", zh: "法国", dial: "+33", sample: "6 12 34 56 78" },
        14 => CountryEntry { iso: "DE", en: "Germany", zh: "德国", dial: "+49", sample: "151 23456789" },
        15 => CountryEntry { iso: "GR", en: "Greece", zh: "希腊", dial: "+30", sample: "691 234 5678" },
        16 => CountryEntry { iso: "HK", en: "Hong Kong", zh: "中国香港", dial: "+852", sample: "5123 4567" },
        17 => CountryEntry { iso: "IN", en: "India", zh: "印度", dial: "+91", sample: "81234-56789" },
        18 => CountryEntry { iso: "ID", en: "Indonesia", zh: "印度尼西亚", dial: "+62", sample: "812-3456-7890" },
        19 => CountryEntry { iso: "IE", en: "Ireland", zh: "爱尔兰", dial: "+353", sample: "85 012 3456" },
        20 => CountryEntry { iso: "IL", en: "Israel", zh: "以色列", dial: "+972", sample: "50-234-5678" },
        21 => CountryEntry { iso: "IT", en: "Italy", zh: "意大利", dial: "+39", sample: "312 345 6789" },
        22 => CountryEntry { iso: "JP", en: "Japan", zh: "日本", dial: "+81", sample: "90-1234-5678" },
        23 => CountryEntry { iso: "KE", en: "Kenya", zh: "肯尼亚", dial: "+254", sample: "712 123456" },
        24 => CountryEntry { iso: "MX", en: "Mexico", zh: "墨西哥", dial: "+52", sample: "22 2123 4567" },
        25 => CountryEntry { iso: "NL", en: "Netherlands", zh: "荷兰", dial: "+31", sample: "6 12345678" },
        26 => CountryEntry { iso: "NZ", en: "New Zealand", zh: "新西兰", dial: "+64", sample: "21 123 4567" },
        27 => CountryEntry { iso: "NG", en: "Nigeria", zh: "尼日利亚", dial: "+234", sample: "802 123 4567" },
        28 => CountryEntry { iso: "NO", en: "Norway", zh: "挪威", dial: "+47", sample: "406 12 345" },
        29 => CountryEntry { iso: "PK", en: "Pakistan", zh: "巴基斯坦", dial: "+92", sample: "301 2345678" },
        30 => CountryEntry { iso: "PE", en: "Peru", zh: "秘鲁", dial: "+51", sample: "912 345 678" },
        31 => CountryEntry { iso: "PH", en: "Philippines", zh: "菲律宾", dial: "+63", sample: "905 123 4567" },
        32 => CountryEntry { iso: "PL", en: "Poland", zh: "波兰", dial: "+48", sample: "512 345 678" },
        33 => CountryEntry { iso: "PT", en: "Portugal", zh: "葡萄牙", dial: "+351", sample: "912 345 678" },
        34 => CountryEntry { iso: "SA", en: "Saudi Arabia", zh: "沙特阿拉伯", dial: "+966", sample: "51 234 5678" },
        35 => CountryEntry { iso: "SG", en: "Singapore", zh: "新加坡", dial: "+65", sample: "8123 4567" },
        36 => CountryEntry { iso: "ZA", en: "South Africa", zh: "南非", dial: "+27", sample: "71 123 4567" },
        37 => CountryEntry { iso: "KR", en: "South Korea", zh: "韩国", dial: "+82", sample: "10-2000-0000" },
        38 => CountryEntry { iso: "ES", en: "Spain", zh: "西班牙", dial: "+34", sample: "612 34 56 78" },
        39 => CountryEntry { iso: "SE", en: "Sweden", zh: "瑞典", dial: "+46", sample: "70 123 45 67" },
        40 => CountryEntry { iso: "CH", en: "Switzerland", zh: "瑞士", dial: "+41", sample: "78 123 45 67" },
        41 => CountryEntry { iso: "TW", en: "Taiwan", zh: "中国台湾", dial: "+886", sample: "912 345 678" },
        42 => CountryEntry { iso: "TH", en: "Thailand", zh: "泰国", dial: "+66", sample: "81 234 5678" },
        43 => CountryEntry { iso: "TR", en: "Turkey", zh: "土耳其", dial: "+90", sample: "501 234 56 78" },
        44 => CountryEntry { iso: "UA", en: "Ukraine", zh: "乌克兰", dial: "+380", sample: "50 123 45 67" },
        45 => CountryEntry { iso: "AE", en: "United Arab Emirates", zh: "阿联酋", dial: "+971", sample: "50 123 4567" },
        46 => CountryEntry { iso: "GB", en: "United Kingdom", zh: "英国", dial: "+44", sample: "7400 123456" },
        47 => CountryEntry { iso: "US", en: "United States", zh: "美国", dial: "+1", sample: "(201) 555-0123" },
        _ => CountryEntry { iso: "VN", en: "Vietnam", zh: "越南", dial: "+84", sample: "91 234 56 78" },
    }
}

fn find_country_by_iso(iso: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < country_count() {
        if country_at(i).iso == iso { return i; }
        i += 1;
    }
    0
}

fn trigger_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "country")
}

fn list_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "countries")
}

fn option_id(id: const u8[:], country_idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "country-opt"), country_idx)
}

fn lower_ascii(c: u8) -> u8 {
    if c >= 'A' && c <= 'Z' { return c + 32; }
    c
}

fn trim_ws(s: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    var hi = s.len;
    while lo < hi && (s[lo] == ' ' || s[lo] == '\t' || s[lo] == '\n' || s[lo] == '\r') { lo += 1; }
    while hi > lo && (s[hi - 1] == ' ' || s[hi - 1] == '\t' || s[hi - 1] == '\n' || s[hi - 1] == '\r') { hi -= 1; }
    s[lo..hi]
}

fn contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    let limit = hay.len - needle.len + 1;
    var i: i64 = 0;
    while i < limit {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if lower_ascii(hay[i + j]) != lower_ascii(needle[j]) { ok = false; break; }
            j += 1;
        }
        if ok { return true; }
        i += 1;
    }
    false
}

fn phone_value(pi: const PhoneInput&) -> PhoneValue {
    let c = country_at(pi.country);
    let raw = trim_ws(pi.edit.text_value());
    var digits: u8[..32] = [];
    var ri: i64 = 0;
    while ri < raw.len {
        let b = raw[ri];
        if b >= '0' && b <= '9' && digits.len < 32 { digits.push(b); }
        ri += 1;
    }
    var nat: u8[..32] = [];
    let dial_digits_start: i64 = if c.dial.len > 0 && c.dial[0] == '+' { 1 } else { 0 };
    let dial_digits = c.dial[dial_digits_start..c.dial.len];
    if raw.len > 0 && raw[0] == '+' && digits.len >= dial_digits.len && digits[0..dial_digits.len] == dial_digits {
        nat.append(digits[dial_digits.len..digits.len]);
    } else {
        nat.append(digits);
    }
    let possible = if c.iso == "US" || c.iso == "CA" {
        nat.len == 10
    } else if c.iso == "CN" {
        nat.len == 11
    } else {
        let max_len = 16 - c.dial.len;
        nat.len >= 4 && nat.len <= max_len
    };
    var intl: u8[..40] = [];
    intl.append(c.dial);
    let room = min(40 - intl.len, nat.len);
    if room > 0 { intl.append(nat[0..room]); }
    PhoneValue {
        country: c.iso,
        national: nat,
        international: intl,
        possible: possible,
    }
}

fn format_us_ca_if_complete(pi: PhoneInput&) {
    let val = pi.phone_value();
    if (val.country == "US" || val.country == "CA") && val.national.len == 10 {
        var fmt: u8[..32] = [];
        fmt.push('(');
        fmt.append(val.national[0..3]);
        fmt.append(") ");
        fmt.append(val.national[3..6]);
        fmt.push('-');
        fmt.append(val.national[6..10]);
        pi.edit.set_text(fmt);
    }
}

fn match_countries(raw_q: const u8[:]) -> i64[..64] {
    let q = trim_ws(raw_q);
    var out: i64[..64] = [];
    var i: i64 = 0;
    while i < country_count() {
        let c = country_at(i);
        if contains_ci(c.iso, q) || contains_ci(c.en, q) || contains_ci(c.zh, q) || contains_ci(c.dial, q) {
            out.push(i);
        }
        i += 1;
    }
    out
}

fn flag_box(ui: kui_ui::Ui&, iso: const u8[:]) -> kui_ui::El {
    kui_ui::div(ui)
        .w(20.0)
        .h(20.0)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .w(20.0)
                .h(15.0)
                .rounded(1.5)
                .overflow_hidden()
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::phone_flag_el(ui, iso, 20.0))
        )
}

fn new(id_str: const u8[:], label: const u8[:], iso: const u8[:]) -> PhoneInput {
    let idx = find_country_by_iso(iso);
    let c = country_at(idx);
    let base = kui_ui::eid_hash(id_str);
    PhoneInput {
        id_str: id_str,
        label: label,
        country: idx,
        edit: kui::editor_new(str(id_str, "-num"), kui::InputMode.Single, c.sample),
        query: kui::editor_new(str(id_str, "-q"), kui::InputMode.Combobox, "Country or calling code…"),
        open: false,
        active: idx,
        reveal_active: false,
        clearing_search: false,
        direction: 1.0,
        reveal: kui::form_reveal_new(false, kui_ui::eid_child(base, "reveal")),
        indicator: kui_ui::slide_snappy(0.0),
        dial: kui::rolling_value_new(),
    }
}

fn choose_country(pi: PhoneInput&, idx: i64, ui: kui_ui::Ui&) {
    let clamped = clamp(idx, 0, country_count() - 1);
    pi.direction = if clamped >= pi.country { 1.0 } else { -1.0 };
    pi.country = clamped;
    pi.edit.placeholder = country_at(pi.country).sample;
    pi.open = false;
    ui.set_focus(pi.edit.id, false);
    ui.request_animation_frame();
}

fn toggle_picker(pi: PhoneInput&, ui: kui_ui::Ui&, trig_id: u64, l_id: u64, keyboard: bool) {
    pi.open = !pi.open;
    if pi.open {
        pi.clearing_search = pi.query.text_value().len > 0;
        pi.query.set_text("");
        ui.set_focus(pi.query.id, keyboard);
        pi.query.was_focused = true;
        pi.active = pi.country;
        pi.indicator.reset(pi.active);
        ui.state_of(l_id).scroll_y = 0.0;
        pi.reveal_active = true;
    } else {
        ui.set_focus(trig_id, keyboard);
    }
    ui.request_animation_frame();
}

fn reveal_country_row(ui: kui_ui::Ui&, l_id: u64, active: i64, count: i64, view_h: f32) {
    if count <= 0 { return; }
    let step = ROW_HEIGHT + ROW_GAP;
    let total_h = max(0.0, count * step - ROW_GAP);
    let max_scroll = max(0.0, total_h - view_h);
    let top = active * step;
    let bot = top + ROW_HEIGHT;
    let st .= ui.state_of(l_id);
    if top < st.scroll_y {
        st.scroll_y = clamp(top, 0.0, max_scroll);
    } else if bot > st.scroll_y + view_h {
        st.scroll_y = clamp(bot - view_h, 0.0, max_scroll);
    }
}

fn render(pi: PhoneInput&, ui: kui_ui::Ui&) -> kui_ui::El, PhoneValue {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;

    let base = kui_ui::eid_hash(pi.id_str);
    let trig_id = trigger_id(pi.id_str);
    let l_id = list_id(pi.id_str);

    if pi.reveal.panel_id == 0 {
        pi.reveal = kui::form_reveal_new(pi.open, kui_ui::eid_child(base, "reveal"));
    }

    let c = country_at(pi.country);
    pi.edit.placeholder = c.sample;
    pi.query.placeholder = kui::tr(ui, "Country or calling code…", "国家、地区或区号…");

    let was_open = pi.open;
    let root_b = ui.bounds_of(base);
    let has_root_b = root_b.size.width > 0.0 || root_b.size.height > 0.0;

    // Trigger click or Up/Down when closed
    let trig_key_open = !was_open && ui.is_focused(trig_id)
        && (ui.key_pressed_named("Up") || ui.key_pressed_named("Down"));
    if ui.was_clicked(trig_id) || trig_key_open {
        toggle_picker(pi, ui, trig_id, l_id, ui.click_from_keyboard || trig_key_open);
    }

    // Handle phone input typing (format US/CA ONLY on Blurred, never hijack typing on Changed!)
    let ed_ev = pi.edit.handle_input(ui);
    if ed_ev == kui::EditEvent.Blurred {
        pi.format_us_ca_if_complete();
    }

    // Handle outside click while open
    if was_open && pi.open && has_root_b && ui.mouse_down_outside(root_b) {
        pi.open = false;
        ui.request_animation_frame();
    }

    // Handle query input, keyboard navigation, and row clicks while open
    var matches = match_countries(pi.query.text_value());
    if was_open && pi.open {
        // Check option clicks before query blur/events
        var clicked_country: i64 = -1;
        var mi: i64 = 0;
        while mi < matches.len {
            let ci = matches[mi];
            if ui.was_clicked(option_id(pi.id_str, ci)) {
                clicked_country = ci;
                break;
            }
            mi += 1;
        }
        if clicked_country >= 0 {
            pi.choose_country(clicked_country, ui);
        } else {
            let q_focused = ui.is_focused(pi.query.id);
            let q_empty_before = pi.query.text_value().len == 0;
            if q_focused && ui.key_pressed_named("Tab") {
                pi.open = false;
            } else if q_focused && matches.len > 0 && q_empty_before && ui.key_pressed_named("Home") {
                pi.active = 0;
                pi.reveal_active = true;
            } else if q_focused && matches.len > 0 && q_empty_before && ui.key_pressed_named("End") {
                pi.active = matches.len - 1;
                pi.reveal_active = true;
            } else if q_focused && matches.len > 0 && ui.key_pressed_named("PageUp") {
                pi.active = max(0, pi.active - 8);
                pi.reveal_active = true;
            } else if q_focused && matches.len > 0 && ui.key_pressed_named("PageDown") {
                pi.active = min(matches.len - 1, pi.active + 8);
                pi.reveal_active = true;
            } else {
                let q_ev = pi.query.handle_input(ui);
                if q_ev == kui::EditEvent.Changed {
                    matches = match_countries(pi.query.text_value());
                    let opening = pi.clearing_search && pi.query.text_value().len == 0;
                    pi.clearing_search = false;
                    if !opening {
                        pi.active = 0;
                        ui.state_of(l_id).scroll_y = 0.0;
                        pi.indicator.reset(0.0);
                        pi.reveal_active = true;
                    }
                } else if q_ev == kui::EditEvent.Cancelled {
                    toggle_picker(pi, ui, trig_id, l_id, true);
                } else if q_ev == kui::EditEvent.NavigateDown && matches.len > 0 {
                    pi.active = min(matches.len - 1, pi.active + 1);
                    pi.reveal_active = true;
                } else if q_ev == kui::EditEvent.NavigateUp && matches.len > 0 {
                    pi.active = max(0, pi.active - 1);
                    pi.reveal_active = true;
                } else if q_ev == kui::EditEvent.Submitted && matches.len > 0 {
                    let pick = clamp(pi.active, 0, matches.len - 1);
                    pi.choose_country(matches[pick], ui);
                }
            }
        }
    }

    // Hover updates active only on pointer movement
    if pi.open && ui.has_mouse_move() {
        var hi: i64 = 0;
        while hi < matches.len {
            let ci = matches[hi];
            if ui.is_hovered(option_id(pi.id_str, ci)) {
                pi.active = hi;
                break;
            }
            hi += 1;
        }
    }

    let progress = pi.reveal.sample(ui, pi.open, 0.40, 0.32);
    pi.indicator.duration(pi.active, 0.28, rm);
    let ind_v, ind_active = pi.indicator.value(rm);
    if ind_active { ui.request_animation_frame(); }

    let c_now = country_at(pi.country);
    let country_name_now = if zh { c_now.zh } else { c_now.en };
    let trig_aria = str(country_name_now, " ", c_now.dial);
    let dial_el = kui::rolling_value_label(pi.dial, ui, c_now.dial, pi.direction);

    let trigger_btn = kui::form_button(ui, trig_id, "")
        .aria_label(trig_aria)
        .expanded(pi.open)
        .child(flag_box(ui, c_now.iso))
        .child(dial_el)
        .child(kui::glyph_icon(ui, kui::Glyph.Down, 13.0, p.faint));

    let num_line = kui::input_line(
        ui,
        pi.edit,
        pi.edit.placeholder,
        14.0,
        30.0,
        p.ink,
        p.faint,
        p.hover,
    ).aria_label(pi.label);

    let field_row = kui::form_row(ui, 8.0)
        .w_full()
        .h(44.0)
        .p(4.0)
        .rounded(r)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .child(trigger_btn)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .h(30.0)
                .flex_row()
                .items_center()
                .child(num_line)
        );

    var root = kui::form_section(ui, 380.0)
        .id_u64(base)
        .child(kui_ui::text_el(ui, pi.label).text_size(14.0).line_height(20.0).text_color(p.ink))
        .child(field_row);

    if pi.open || progress > 0.0 {
        let height: f32 = if matches.len == 0 {
            44.0
        } else {
            min(LIST_HEIGHT, matches.len * (ROW_HEIGHT + ROW_GAP) - ROW_GAP)
        };
        if pi.reveal_active && matches.len > 0 {
            reveal_country_row(ui, l_id, clamp(pi.active, 0, matches.len - 1), matches.len, height);
            pi.reveal_active = false;
        }

        let q_line = kui::input_line(
            ui,
            pi.query,
            pi.query.placeholder,
            14.0,
            32.0,
            p.ink,
            p.faint,
            p.hover,
        ).aria_label(kui::tr(ui, "Find country", "搜索国家或地区"));

        var rows = kui::form_col(ui, ROW_GAP)
            .id_u64(l_id)
            .role(kgpui::Role.ListBox)
            .aria_label(kui::tr(ui, "Countries", "国家或地区"))
            .relative()
            .w_full()
            .h(height)
            .overflow_y_scroll();

        rows = rows.child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .right(0.0)
                .top((ROW_HEIGHT + ROW_GAP) * ind_v)
                .h(ROW_HEIGHT)
                .rounded(r)
                .bg(p.hover)
                .opacity(if matches.len == 0 { 0.0 } else { 1.0 })
        );

        if matches.len == 0 {
            rows = rows.child(
                kui_ui::div(ui)
                    .px_pad(10.0)
                    .py_pad(12.0)
                    .child(kui_ui::text_el(ui, kui::tr(ui, "No countries found", "没有匹配的国家")).text_size(14.0).text_color(p.faint))
            );
        } else {
            var pos: i64 = 0;
            while pos < matches.len {
                let ci = matches[pos];
                let item = country_at(ci);
                let opt_id = option_id(pi.id_str, ci);
                let is_sel = ci == pi.country;
                let is_act = pos == pi.active;
                let cname = if zh { item.zh } else { item.en };

                var check_slot = kui_ui::div(ui).size(16.0).flex_none().flex_row().items_center().justify_center();
                if is_sel {
                    check_slot = check_slot.child(kui::glyph_icon(ui, kui::Glyph.Check, 16.0, p.ink));
                }

                let row_el = kui::face(ui, "", str(cname, " ", item.dial), ROW_HEIGHT, r, kui::Tone.Clear)
                    .id_u64(opt_id)
                    .role(kgpui::Role.ListBoxOption)
                    .tab_index(-1)
                    .selected(is_sel)
                    .w_full()
                    .h(ROW_HEIGHT)
                    .flex_none()
                    .gap(10.0)
                    .px_pad(10.0)
                    .justify_start()
                    .child(flag_box(ui, item.iso))
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .child(
                                kui_ui::text_el(ui, cname)
                                    .text_size(14.0)
                                    .font_medium()
                                    .text_color(if is_act || is_sel { p.ink } else { p.secondary })
                                    .truncate()
                            )
                    )
                    .child(kui_ui::text_el(ui, item.dial).text_size(12.0).text_color(p.faint).flex_none().whitespace_nowrap())
                    .child(check_slot);
                rows = rows.child(row_el);
                pos += 1;
            }
        }

        let inner_panel = kui::form_panel(ui)
            .w_full()
            .child(kui_ui::div(ui).w_full().h(32.0).flex_row().items_center().child(q_line))
            .child(rows);

        let wrapped = kui::form_reveal_wrap(pi.reveal, ui, inner_panel, progress, pi.open, height + 56.0, 0.0)
            .w(min(105.0 + 275.0 * progress, max(1.0, ui.viewport_w)));
        root = root.child(wrapped);
    }

    root = root.child(
        kui::form_hint(ui, kui::tr(ui, "Type + to search by calling code", "输入 + 可按国际区号搜索"))
    );

    let val = pi.phone_value();
    return root, val;
}

var phone_demos: PhoneInput[24] = [PhoneInput { id_str: "phone-input", .. }; 24];
var demo_notices: u8[..96][24] = [[]; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = clamp(ui.preview_slot, 0, 23);
    let g_phone .= phone_demos[slot];
    let notice .= demo_notices[slot];
    var dk: u8[..48] = [];
    format(dk, "demo:phone_input:s", slot);
    if kui_ui::begin_demo(ui, dk, true) {
        g_phone = new("phone-input", "Mobile number", "US");
        notice.resize(0);
    }
    g_phone.label = kui::tr(ui, "Mobile number", "手机号码");

    let p = kui::paint_get();
    let r = kui::surface_radius();
    let el, val = g_phone.render(ui);
    if ui.events.len > 0 && ui.is_focused(g_phone.edit.id) { notice.resize(0); }

    let send_id = kui_ui::eid_hash("phone-send-code");
    if ui.was_clicked(send_id) && val.possible {
        notice.resize(0);
        let prefix = kui::tr(ui, "Demo verification", "模拟验证");
        notice.append(prefix);
        notice.append(": ");
        let room = min(96 - notice.len, val.international.len);
        if room > 0 { notice.append(val.international[0..room]); }
    }

    var send_btn = kui::face(ui, "", kui::tr(ui, "Send code", "发送验证码"), 32.0, r, kui::Tone.Primary)
        .id_u64(send_id)
        .tab_index(if val.possible { 0 } else { -1 })
        .w(min(380.0, max(1.0, ui.viewport_w)))
        .text(kui::tr(ui, "Send code", "发送验证码"));
    if !val.possible {
        send_btn = send_btn.disabled(true).opacity(0.45).cursor(kgpui::CursorStyle.Arrow);
    }

    var wrap = kui_ui::div(ui)
        .w_full()
        .min_h(309.0)
        .flex_col()
        .items_center()
        .justify_start()
        .gap(16.0)
        .child(el)
        .child(send_btn);
    if notice.len > 0 {
        wrap = wrap.child(kui::form_hint(ui, notice));
    }
    wrap
}
