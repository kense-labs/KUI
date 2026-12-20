// MoneyInput — Minor-unit currency input with 0..=18 precision arithmetic, multi-currency picker,
// real input_line caret/selection, quick-add chips, critically damped refusal kick, and transfer demo.
// Source-to-source pure-K translation of KUI registry/src/components/money_input.rs and apps/story/src/extra_story/inputs.rs.

namespace kui_money_input;

import std;
import math;
import dictionary;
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
import primitives.editor;
import primitives.glyph;
import primitives.portraits;

let MONEY_I64_MAX: i64 = 9223372036854775807;
let MONEY_I64_MIN: i64 = -9223372036854775807 - 1;

struct MoneyChanged {
    minor: i64 = 0,
}

struct CurrencySpec {
    code: const u8[:] = "",
    symbol: const u8[:] = "",
    name: const u8[:] = "",
    precision: i64 = 2,
}

struct MoneyInput {
    id_str: const u8[:],
    label: const u8[:] = "",
    description: const u8[:] = "",
    symbol_str: const u8[:] = "$",
    code_str: const u8[:] = "USD",
    precision_val: i64 = 2,
    currency_idx: i64 = 0,
    currencies: CurrencySpec[8] = [CurrencySpec {}; 8],
    currency_count: i64 = 4,
    menu_open: bool = false,
    value: i64 = 4200,
    min_val: i64 = 0,
    max_val: i64 = 248000,
    editor: kui::Editor = kui::Editor { id: 0, .. },
    error: bool = false,
    disabled: bool = false,
    composing: bool = false,
    chips: i64[..8] = [],
    kick: kui_ui::Slide = kui_ui::Slide {},
    refused_at: f64 = -10.0,
}

fn abs_i64_u64(v: i64) -> u64 {
    if v >= 0 { return v as u64; }
    ((-(v + 1)) as u64) + 1
}

fn pow10_u64(p: i64) -> u64 {
    var r: u64 = 1;
    let n = clamp(p, 0, 18);
    var i: i64 = 0;
    while i < n {
        r *= 10;
        i += 1;
    }
    r
}

fn pow10_i64(p: i64) -> i64 {
    pow10_u64(p) as i64
}

fn sat_add_i64(a: i64, b: i64) -> i64 {
    if b > 0 && a > MONEY_I64_MAX - b { return MONEY_I64_MAX; }
    if b < 0 && a < MONEY_I64_MIN - b { return MONEY_I64_MIN; }
    a + b
}

fn group_u64_buf(val: u64) -> u8[..32] {
    var out: u8[..32] = [];
    let s = str(val);
    var i: i64 = 0;
    while i < s.len {
        if i > 0 && ((s.len - i) % 3) == 0 && out.len < 32 {
            out.push(',');
        }
        if out.len < 32 { out.push(s[i]); }
        i += 1;
    }
    out
}

fn group_whole_buf(whole_val: i64) -> u8[..32] {
    group_u64_buf(abs_i64_u64(whole_val))
}

// Overflow-safe grouped decimal formatting across full i64 range and precision 0..=18.
fn decimal_grouped(value: i64, precision: i64) -> u8[..48] {
    var out: u8[..48] = [];
    let neg = value < 0;
    let mag = abs_i64_u64(value);
    if neg { out.push('-'); }
    let prec = clamp(precision, 0, 18);
    if prec == 0 {
        out.append(group_u64_buf(mag));
        return out;
    }
    let scale = pow10_u64(prec);
    let whole = mag / scale;
    let frac = mag % scale;
    out.append(group_u64_buf(whole));
    out.push('.');
    let fstr = str(frac);
    var zpad: i64 = fstr.len;
    while zpad < prec {
        if out.len < 48 { out.push('0'); }
        zpad += 1;
    }
    let room = min(48 - out.len, fstr.len);
    if room > 0 { out.append(fstr[0..room]); }
    out
}

// Overflow-checked decimal parser across full i64::MIN..=i64::MAX and precision 0..=18.
fn parse_minor(raw: const u8[:], precision: i64) -> i64, bool {
    let prec = clamp(precision, 0, 18);
    var cleaned: u8[..64] = [];
    var ri: i64 = 0;
    while ri < raw.len {
        let ch = raw[ri];
        if ch != ',' && ch != ' ' && ch != '\t' && cleaned.len < 64 {
            cleaned.push(ch);
        }
        ri += 1;
    }
    if cleaned.len == 0 { return 0, false; }
    var i: i64 = 0;
    var neg = false;
    if cleaned[0] == '-' { neg = true; i = 1; }
    let max_mag: u64 = if neg { (MONEY_I64_MAX as u64) + 1 } else { MONEY_I64_MAX as u64 };

    var whole: u64 = 0;
    var whole_digits: i64 = 0;
    while i < cleaned.len && cleaned[i] != '.' {
        let ch = cleaned[i];
        if ch < '0' || ch > '9' { return 0, false; }
        let d = (ch - '0') as u64;
        if whole > (max_mag - d) / 10 { return 0, false; }
        whole = whole * 10 + d;
        whole_digits += 1;
        i += 1;
    }
    if whole_digits == 0 { return 0, false; }

    var frac: u64 = 0;
    var frac_digits: i64 = 0;
    if i < cleaned.len && cleaned[i] == '.' {
        if prec == 0 { return 0, false; }
        i += 1;
        while i < cleaned.len {
            let ch = cleaned[i];
            if ch < '0' || ch > '9' { return 0, false; }
            let d = (ch - '0') as u64;
            frac_digits += 1;
            if frac_digits > prec { return 0, false; }
            frac = frac * 10 + d;
            i += 1;
        }
    }

    let scale = pow10_u64(prec);
    let frac_scaled = frac * pow10_u64(prec - frac_digits);
    if whole > max_mag / scale { return 0, false; }
    let whole_scaled = whole * scale;
    if frac_scaled > max_mag - whole_scaled { return 0, false; }
    let mag = whole_scaled + frac_scaled;

    if neg {
        if mag == (MONEY_I64_MAX as u64) + 1 { return MONEY_I64_MIN, true; }
        return -(mag as i64), true;
    }
    return mag as i64, true;
}

// Saturating precision conversion without overflow across 0..=18.
fn rescale_minor(val: i64, from_p: i64, to_p: i64) -> i64 {
    let fp = clamp(from_p, 0, 18);
    let tp = clamp(to_p, 0, 18);
    if fp == tp { return val; }
    let neg = val < 0;
    let mag = abs_i64_u64(val);
    if tp > fp {
        let factor = pow10_u64(tp - fp);
        let limit: u64 = if neg { (MONEY_I64_MAX as u64) + 1 } else { MONEY_I64_MAX as u64 };
        if mag > limit / factor {
            return if neg { MONEY_I64_MIN } else { MONEY_I64_MAX };
        }
        let scaled = mag * factor;
        if neg {
            if scaled == (MONEY_I64_MAX as u64) + 1 { return MONEY_I64_MIN; }
            return -(scaled as i64);
        }
        return scaled as i64;
    }
    let div = pow10_u64(fp - tp);
    let scaled = mag / div;
    if neg { return -(scaled as i64); }
    scaled as i64
}

fn default_currencies_arr() -> CurrencySpec[8] {
    var arr: CurrencySpec[8] = [CurrencySpec {}; 8];
    arr[0] = CurrencySpec { code: "USD", symbol: "$", name: "US Dollar", precision: 2 };
    arr[1] = CurrencySpec { code: "EUR", symbol: "€", name: "Euro", precision: 2 };
    arr[2] = CurrencySpec { code: "GBP", symbol: "£", name: "British Pound", precision: 2 };
    arr[3] = CurrencySpec { code: "JPY", symbol: "¥", name: "Japanese Yen", precision: 0 };
    arr
}

fn new(id_str: const u8[:], label: const u8[:], value: i64, min_v: i64, max_v: i64) -> MoneyInput {
    let lo = min(min_v, max_v);
    let hi = max(min_v, max_v);
    let clamped = clamp(value, lo, hi);
    var mi = MoneyInput {
        id_str: id_str,
        label: label,
        symbol_str: "$",
        code_str: "USD",
        precision_val: 2,
        currencies: default_currencies_arr(),
        currency_count: 4,
        value: clamped,
        min_val: lo,
        max_val: hi,
        editor: kui::editor_new(str(id_str, "-ed"), kui::InputMode.Single, "0.00"),
        kick: kui_ui::slide_new(0.0),
        ..
    };
    mi.editor.set_text(decimal_grouped(clamped, 2));
    mi
}

fn with_symbol(mi: MoneyInput, sym: const u8[:]) -> MoneyInput {
    MoneyInput { symbol_str: sym, ..mi }
}

fn with_description(mi: MoneyInput, desc: const u8[:]) -> MoneyInput {
    MoneyInput { description: desc, ..mi }
}

fn with_precision(mi: MoneyInput, prec: i64) -> MoneyInput {
    let p = clamp(prec, 0, 18);
    var out = MoneyInput { precision_val: p, ..mi };
    out.editor.set_text(decimal_grouped(out.value, p));
    out
}

fn with_currencies(mi: MoneyInput, specs: const CurrencySpec[:]) -> MoneyInput {
    var out = mi;
    let cnt = min(specs.len, 8);
    out.currency_count = cnt;
    var i: i64 = 0;
    while i < cnt {
        out.currencies[i] = specs[i];
        i += 1;
    }
    if cnt > 0 {
        out.currency_idx = 0;
        out.code_str = specs[0].code;
        out.symbol_str = specs[0].symbol;
        out.precision_val = clamp(specs[0].precision, 0, 18);
        out.editor.set_text(decimal_grouped(out.value, out.precision_val));
    }
    out
}

fn with_quick_add(mi: MoneyInput, values: const i64[:]) -> MoneyInput {
    var out = mi;
    out.chips.resize(0);
    var i: i64 = 0;
    while i < values.len && out.chips.len < 8 {
        out.chips.push(values[i]);
        i += 1;
    }
    out
}

fn minor_units(mi: const MoneyInput&) -> i64 { mi.value }
fn currency_code(mi: const MoneyInput&) -> const u8[:] { mi.code_str }
fn symbol(mi: const MoneyInput&) -> const u8[:] { mi.symbol_str }
fn precision(mi: const MoneyInput&) -> i64 { mi.precision_val }

fn set_disabled(mi: MoneyInput&, d: bool) {
    mi.disabled = d;
    mi.editor.disabled = d;
    if d { mi.menu_open = false; }
}

fn sync_editor_if_changed(ed: kui::Editor&, s: const u8[:]) {
    var n = min(s.len, 256);
    while n > 0 && n < s.len && (s[n] & 0xc0) == 0x80 { n -= 1; }
    if ed.value != s[0..n] {
        var buf: u8[..256] = [];
        if n > 0 { buf.append(s[0..n]); }
        ed.value = buf;
        ed.cursor = ed.value.len;
        ed.select_all = false;
    }
}

fn set_precision(mi: MoneyInput&, prec: i64) -> bool {
    if mi.composing { return false; }
    mi.precision_val = clamp(prec, 0, 18);
    sync_editor_if_changed(mi.editor, decimal_grouped(mi.value, mi.precision_val));
    true
}

fn active_spec(mi: const MoneyInput&) -> CurrencySpec {
    if mi.currency_count > 0 {
        return mi.currencies[clamp(mi.currency_idx, 0, mi.currency_count - 1)];
    }
    CurrencySpec { code: mi.code_str, symbol: mi.symbol_str, name: "", precision: mi.precision_val }
}

fn set_minor(mi: MoneyInput&, next_v: i64) -> bool {
    if mi.composing { return false; }
    let clamped = clamp(next_v, mi.min_val, mi.max_val);
    mi.error = next_v != clamped;
    let changed = clamped != mi.value;
    mi.value = clamped;
    sync_editor_if_changed(mi.editor, decimal_grouped(clamped, mi.precision_val));
    changed
}

fn try_set_value(mi: MoneyInput&, next_v: i64) -> bool {
    if mi.composing { return false; }
    let _ = mi.set_minor(next_v);
    true
}

fn set_value(mi: MoneyInput&, next_v: i64) {
    let _ = mi.try_set_value(next_v);
}

fn refuse(mi: MoneyInput&, toward: f32, now: f64, rm: bool = false) {
    mi.kick.release(0.0, toward * 160.0, 0.42, rm);
    mi.refused_at = now;
}

fn nudge(mi: MoneyInput&, delta: i64, now: f64, rm: bool = false) -> bool {
    if mi.composing { return false; }
    let from = mi.value;
    let next = sat_add_i64(from, delta);
    if next > mi.max_val {
        var changed = false;
        if from < mi.max_val { changed = mi.set_minor(mi.max_val); }
        mi.refuse(1.0, now, rm);
        return changed;
    }
    if next < mi.min_val {
        if from <= mi.min_val {
            mi.refuse(-1.0, now, rm);
            return false;
        }
        return mi.set_minor(mi.min_val);
    }
    mi.set_minor(next)
}

fn select_currency(mi: MoneyInput&, idx: i64) -> bool {
    if mi.composing || mi.currency_count <= 0 { return false; }
    let ci = clamp(idx, 0, mi.currency_count - 1);
    let sp = mi.currencies[ci];
    let old_p = mi.precision_val;
    let new_p = clamp(sp.precision, 0, 18);
    let converted = rescale_minor(mi.value, old_p, new_p);
    mi.currency_idx = ci;
    mi.code_str = sp.code;
    mi.symbol_str = sp.symbol;
    mi.precision_val = new_p;
    mi.menu_open = false;
    mi.set_minor(clamp(converted, mi.min_val, mi.max_val))
}

fn format_range_text(mi: const MoneyInput&, ui: const kui_ui::Ui&) -> u8[>..] {
    let has_min = mi.min_val > MONEY_I64_MIN;
    let has_max = mi.max_val < MONEY_I64_MAX;
    if !has_min && !has_max { return str(""); }
    if has_min && has_max {
        return str(
            mi.symbol_str, decimal_grouped(mi.min_val, mi.precision_val),
            kui::tr(ui, " to ", " 至 "),
            mi.symbol_str, decimal_grouped(mi.max_val, mi.precision_val),
        );
    }
    if has_max {
        return str(kui::tr(ui, "Up to ", "最高 "), mi.symbol_str, decimal_grouped(mi.max_val, mi.precision_val));
    }
    str(kui::tr(ui, "At least ", "最低 "), mi.symbol_str, decimal_grouped(mi.min_val, mi.precision_val))
}

fn render(mi: MoneyInput&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let warning = kui::theme_global().tokens.colors.warning;
    let base = kui_ui::eid_hash(mi.id_str);
    let field_id = kui_ui::eid_child(base, "field");
    let curr_btn_id = kui_ui::eid_child(base, "money-currency-trigger");
    let menu_id = kui_ui::eid_child(base, "money-currency-menu");
    var changed = false;

    mi.editor.disabled = mi.disabled;
    let scale_factor = max(1, pow10_i64(mi.precision_val));

    // Currency dropdown toggle, option select, outside click & Escape dismissal
    let show_curr_picker = mi.currency_count > 1;
    if show_curr_picker && !mi.disabled && ui.was_clicked(curr_btn_id) {
        mi.menu_open = !mi.menu_open;
    }
    if mi.menu_open && !mi.disabled {
        if ui.key_pressed_named("Escape") {
            mi.menu_open = false;
        } else {
            let trig_b = ui.bounds_of(curr_btn_id);
            let menu_b = ui.bounds_of(menu_id);
            if menu_b.size.width > 1.0 && ui.mouse_down_outside2(trig_b, menu_b) {
                mi.menu_open = false;
            }
        }
    }
    if mi.menu_open && !mi.disabled {
        var ci: i64 = 0;
        while ci < mi.currency_count {
            let opt_id = kui_ui::eid_index(kui_ui::eid_child(base, "money-currency-opt"), ci);
            if ui.was_clicked(opt_id) {
                if mi.select_currency(ci) { changed = true; }
                break;
            }
            ci += 1;
        }
    }

    // Quick-add chip clicks: chip amounts are directly in current minor units (exact money_input.rs)
    let at_max = mi.value >= mi.max_val;
    var chi: i64 = 0;
    while chi < mi.chips.len {
        let cid = kui_ui::eid_index(kui_ui::eid_child(base, "add"), chi);
        if !mi.disabled && ui.was_clicked(cid) {
            let amount = mi.chips[chi];
            if at_max && amount > 0 {
                mi.refuse(1.0, now, rm);
            } else if mi.nudge(amount, now, rm) {
                changed = true;
            }
        }
        chi += 1;
    }

    // Editor keyboard navigation & commit on Submitted or Blurred (NOT Cancelled!)
    if !mi.disabled {
        if ui.is_focused(mi.editor.id) {
            if ui.key_pressed_named("Up") {
                if mi.nudge(scale_factor, now, rm) { changed = true; }
            } else if ui.key_pressed_named("Down") {
                if mi.nudge(-scale_factor, now, rm) { changed = true; }
            }
        }
        let ev = mi.editor.handle_input(ui);
        if ev == kui::EditEvent.Submitted || ev == kui::EditEvent.Blurred {
            if !mi.composing {
                let parsed, ok = parse_minor(mi.editor.text_value(), mi.precision_val);
                if ok && parsed >= mi.min_val && parsed <= mi.max_val {
                    if mi.set_minor(parsed) { changed = true; }
                } else {
                    mi.error = true;
                    sync_editor_if_changed(mi.editor, decimal_grouped(mi.value, mi.precision_val));
                }
            }
        } else if ev == kui::EditEvent.Cancelled {
            mi.menu_open = false;
        }
    }

    // Critically damped refusal kick spring + 1.4s warning flash (clears cleanly even under reduced motion)
    let kick_x, kick_act = mi.kick.value(rm);
    let ref_age = (now - mi.refused_at) as f32;
    let flash_range = mi.refused_at >= 0.0 && ref_age >= 0.0 && ref_age < 1.4;
    if kick_act || flash_range {
        ui.request_animation_frame();
    }

    let focused = ui.is_focused(mi.editor.id);
    if !focused {
        sync_editor_if_changed(mi.editor, decimal_grouped(mi.value, mi.precision_val));
    }

    // Real input_line with caret & selection (30px / 36px height)
    let ed_box = kui::input_line(
        ui,
        mi.editor,
        "0.00",
        30.0,
        36.0,
        p.ink,
        p.faint,
        p.bright.opacity(0.18),
        false,
    );

    let field_hovered = !mi.disabled && (ui.is_hovered(field_id) || ui.is_hovered(mi.editor.id));
    let bdr_col = if mi.error {
        p.danger
    } else if focused || field_hovered {
        p.ink
    } else {
        p.faint
    };

    var amount_row = kui_ui::div(ui)
        .relative()
        .left(if rm { 0.0 } else { kick_x })
        .flex_1()
        .min_w_0()
        .flex_row()
        .child(
            kui_ui::text_el(ui, mi.symbol_str)
                .mr(1.8)
                .text_size(30.0)
                .line_height(36.0)
                .font_medium()
                .text_color(p.secondary)
                .flex_none(),
        )
        .child(ed_box);
    ui.nodes[amount_row.idx].style.align_items = kui_ui::Align.Baseline;

    var field = kui_ui::div(ui)
        .id_u64(field_id)
        .w_full()
        .h(76.0)
        .pl(18.0)
        .pr(if show_curr_picker { 8.0 } else { 18.0 })
        .gap(8.0)
        .rounded(r)
        .border_1()
        .border_color(bdr_col)
        .bg(if mi.disabled { p.tray } else { p.panel })
        .flex_row()
        .items_center()
        .child(amount_row);

    if show_curr_picker {
        let curr_aria = str(kui::tr(ui, "Currency", "币种"), ": ", mi.code_str);
        let curr_trigger = kui_ui::div(ui)
            .id_u64(curr_btn_id)
            .role(kgpui::Role.Button)
            .aria_label(curr_aria)
            .expanded(mi.menu_open)
            .tab_index(if mi.disabled { -1 } else { 0 })
            .flex_none()
            .h(36.0)
            .pl(12.0)
            .pr(8.0)
            .gap(4.0)
            .rounded(r)
            .bg(if mi.menu_open { p.tray } else { kgpui::transparent_black() })
            .hover_bg(p.tray)
            .cursor_pointer()
            .focus_ring(p.focus)
            .flex_row()
            .items_center()
            .child(kui_ui::text_el(ui, mi.code_str).text_size(13.5).font_medium().text_color(p.ink).whitespace_nowrap())
            .child(kui::glyph_icon(ui, if mi.menu_open { kui::Glyph.Up } else { kui::Glyph.Down }, 16.0, p.faint));
        field = field.child(curr_trigger);
    }
    if mi.disabled { field = field.opacity(0.5); }

    var root = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(360.0)
        .flex_col()
        .gap(8.0)
        .child(kui_ui::text_el(ui, mi.label).text_size(14.0).font_medium().text_color(p.ink))
        .child(field);

    // Multi-currency dropdown menu (max_h 288, symbol w=22, check 16px)
    if show_curr_picker && mi.menu_open && !mi.disabled {
        var menu = kui_ui::div(ui)
            .id_u64(menu_id)
            .role(kgpui::Role.ListBox)
            .aria_label(kui::tr(ui, "Currency", "币种"))
            .w(256.0)
            .max_h(288.0)
            .overflow_y_scroll()
            .p(6.0)
            .rounded(r)
            .border_1()
            .border_color(p.line)
            .bg(p.panel)
            .shadow_lg()
            .flex_col()
            .gap(2.0);
        var ci: i64 = 0;
        while ci < mi.currency_count {
            let sp = mi.currencies[ci];
            let opt_id = kui_ui::eid_index(kui_ui::eid_child(base, "money-currency-opt"), ci);
            let sel = sp.code == mi.code_str;
            var opt = kui_ui::div(ui)
                .id_u64(opt_id)
                .role(kgpui::Role.ListBoxOption)
                .aria_label(str(sp.code, " · ", sp.name))
                .selected(sel)
                .tab_index(0)
                .w_full()
                .min_h(36.0)
                .px_pad(10.0)
                .gap(10.0)
                .rounded(r)
                .bg(if sel { p.ink.opacity(0.065) } else { kgpui::transparent_black() })
                .hover_bg(p.ink.opacity(0.065))
                .cursor_pointer()
                .flex_row()
                .items_center()
                .justify_between()
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .items_center()
                        .gap(10.0)
                        .child(kui_ui::div(ui).w(22.0).child(kui_ui::text_el(ui, sp.symbol).text_size(13.5).text_color(p.faint)))
                        .child(kui_ui::text_el(ui, sp.code).text_size(13.0).font_medium().text_color(if sel { p.ink } else { p.secondary }))
                        .child(kui_ui::text_el(ui, sp.name).text_size(12.0).text_color(p.faint)),
                );
            if sel {
                opt = opt.child(kui::glyph_icon(ui, kui::Glyph.Check, 16.0, p.ink));
            }
            menu = menu.child(opt);
            ci += 1;
        }
        root = root.child(
            kui_ui::div(ui).w_full().flex_row().justify_end().child(menu),
        );
    }

    // Quick-add chips + allowed range text (hidden if both empty!)
    let range_txt = format_range_text(mi, ui);
    let has_range = range_txt.len > 0;
    if mi.chips.len > 0 || has_range {
        var bar = kui_ui::div(ui)
            .w_full()
            .mt(4.0)
            .flex_row()
            .flex_wrap()
            .items_center()
            .justify_between()
            .gap(6.0);

        if mi.chips.len > 0 {
            var chips_row = kui_ui::div(ui).flex_row().flex_wrap().items_center().gap(6.0);
            let sf_now = pow10_u64(mi.precision_val);
            chi = 0;
            while chi < mi.chips.len {
                let cid = kui_ui::eid_index(kui_ui::eid_child(base, "add"), chi);
                let amt = mi.chips[chi];
                let mag = abs_i64_u64(amt);
                let major = mag / sf_now;
                let lbl: u8[>..] = if (mag % sf_now) == 0 && major > 0 {
                    str("+", mi.symbol_str, group_u64_buf(major))
                } else {
                    str("+", mi.symbol_str, decimal_grouped(amt, mi.precision_val))
                };
                var chip = kui_ui::div(ui)
                    .id_u64(cid)
                    .role(kgpui::Role.Button)
                    .aria_label(lbl)
                    .tab_index(if mi.disabled { -1 } else { 0 })
                    .flex_none()
                    .h(30.0)
                    .px_pad(12.0)
                    .rounded(r)
                    .border_1()
                    .border_color(p.line)
                    .bg(p.panel)
                    .flex_row()
                    .items_center()
                    .focus_ring(p.focus)
                    .child(kui_ui::text_el(ui, lbl).text_size(12.0).font_medium().text_color(p.ink).whitespace_nowrap());
                if mi.disabled || at_max {
                    chip = chip.opacity(0.45).cursor(kgpui::CursorStyle.Arrow);
                } else {
                    chip = chip.hover_bg(p.tray).cursor_pointer();
                }
                chips_row = chips_row.child(chip);
                chi += 1;
            }
            bar = bar.child(chips_row);
        }
        if has_range {
            bar = bar.child(
                kui_ui::text_el(ui, range_txt)
                    .text_size(12.0)
                    .text_color(if flash_range { warning } else { p.faint })
                    .whitespace_nowrap(),
            );
        }
        root = root.child(bar);
    }

    if mi.error {
        root = root.child(
            kui_ui::text_el(ui, kui::tr(ui, "Enter an amount within the allowed range.", "请输入允许范围内的金额。"))
                .text_size(12.0)
                .text_color(p.danger),
        );
    } else if mi.description.len > 0 {
        root = root.child(kui_ui::text_el(ui, mi.description).text_size(12.0).text_color(p.faint));
    }

    return root, changed;
}

struct MoneyDemoState {
    initialized: bool = false,
    mi: MoneyInput = MoneyInput { id_str: "money-input", .. },
    paid: bool = false,
}

var g_money_demos: MoneyDemoState[24] = [MoneyDemoState { .. }; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let ds .= g_money_demos[ui.preview_slot];
    if ui.begin_demo("demo:money-input", false) || !ds.initialized {
        ds.initialized = true;
        ds.mi = new("money-input", "Amount", 4200, 0, 248000);
        ds.mi.chips.push(2000);
        ds.mi.chips.push(5000);
        ds.mi.chips.push(10000);
        ds.paid = false;
    }
    ds.mi.label = kui::tr(ui, "Amount", "金额");

    let p = kui::paint_get();
    let r = kui::surface_radius();
    let pay_id = kui_ui::eid_hash("transfer-pay");
    if ui.was_clicked(pay_id) {
        ds.paid = !ds.paid;
    }

    let field_el, changed = ds.mi.render(ui);
    if changed { ds.paid = false; }

    let formatted = str(ds.mi.symbol_str, decimal_grouped(ds.mi.value, ds.mi.precision_val));
    let pay_lbl: u8[>..] = if ds.paid {
        str(kui::tr(ui, "Paid", "已支付"), " · ", formatted)
    } else {
        str(kui::tr(ui, "Pay", "支付"), " ", formatted)
    };

    let pay_bg = if ds.paid { p.panel.blend(p.success.opacity(0.10)) } else { p.bright };
    let pay_fg = if ds.paid { p.ink } else { p.inverse };

    // Tone::Success has text only (no unreferenced Check icon)
    var pay_btn = kui_ui::div(ui)
        .id_u64(pay_id)
        .role(kgpui::Role.Button)
        .aria_label(pay_lbl)
        .tab_index(0)
        .w_full()
        .h(40.0)
        .rounded(r)
        .bg(pay_bg)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, pay_lbl).text_size(14.0).font_medium().text_color(pay_fg).whitespace_nowrap());
    if ds.paid {
        pay_btn = pay_btn.border_1().border_color(p.success.opacity(0.40));
    }

    let card = kui_ui::div(ui)
        .w_full()
        .max_w(440.0)
        .p(22.0)
        .rounded(r)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .items_center()
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(360.0)
                .flex_col()
                .gap(16.0)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .pb(14.0)
                        .border_b_1()
                        .border_color(p.line)
                        .flex_row()
                        .items_center()
                        .gap(12.0)
                        .child(kui::collection_portrait(ui, 2, 38.0))
                        .child(
                            kui_ui::div(ui)
                                .flex_1()
                                .min_w_0()
                                .flex_col()
                                .gap(2.0)
                                .child(kui_ui::text_el(ui, kui::tr(ui, "Pay Jasmine Brooks", "向 Jasmine Brooks 付款")).text_size(14.5).font_medium().text_color(p.ink))
                                .child(kui_ui::text_el(ui, kui::tr(ui, "Studio lunch, Thursday", "周四工作室午餐")).text_size(12.5).text_color(p.secondary)),
                        ),
                )
                .child(field_el)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .justify_between()
                        .gap(8.0)
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Balance $2,480.00", "可用余额 $2,480.00")).text_size(12.5).text_color(p.secondary))
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Instant · No fee", "即时到账 · 免手续费")).text_size(12.5).text_color(p.faint)),
                )
                .child(pay_btn),
        );

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .justify_center()
        .child(card)
}
