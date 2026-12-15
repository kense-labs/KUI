// NumberField — Bounded numeric draft with two steppers, direct entry, hold acceleration,
// per-digit RollingValue animation, and keyboard increments.
// Exact 1:1 port of KUI registry/src/components/number_field.rs & apps/story/src/family_story/forms.rs.

namespace kui_number_field;

import std;
import math;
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
import primitives.form_chrome;
import primitives.glyph;

struct HoldState {
    active: bool = false,
    plus: bool = true,
    started_at: f64 = 0.0,
    next_at: f64 = 0.40,
    count: i64 = 0,
}

struct NumberField {
    id_str: const u8[:],
    label: const u8[:] = "",
    min_val: f64 = 1.0,
    max_val: f64 = 100.0,
    step: f64 = 1.0,
    value: f64 = 8.0,
    suffix: const u8[:] = "",
    edit: kui::Editor = kui::Editor { id: 0, .. },
    rolling: kui::RollingValue = kui::RollingValue {},
    direction: f32 = 1.0,
    limit_at: f64 = -10.0,
    hold: HoldState = HoldState {},
    help: u8[..256] = [],
}

// Exact 1e8-snapped decimal formatting matching Rust `(v * 1e8).round() / 1e8` + `to_string()`.
fn format_num_buf(v_in: f64) -> u8[>..] {
    var out: u8[>..] = [];
    if !is_finite(v_in) {
        out.append("0");
        return out;
    }
    var snapped = round(v_in * 100000000.0) / 100000000.0;
    if abs(snapped) < 0.000000005 { snapped = 0.0; }
    let neg = snapped < 0.0;
    let mag = abs(snapped);
    if mag > 90000000000.0 {
        format(out, snapped);
        return out;
    }
    let scaled = round(mag * 100000000.0) as i64;
    let whole = scaled / 100000000;
    let frac = scaled % 100000000;
    if neg { out.push('-'); }
    format(out, whole);
    if frac > 0 {
        out.push('.');
        var digits: u8[8] = ['0'; 8];
        var rem = frac;
        var idx: i64 = 7;
        while idx >= 0 {
            digits[idx] = (48 + (rem % 10)) as u8;
            rem /= 10;
            idx -= 1;
        }
        var last: i64 = 8;
        while last > 0 && digits[last - 1] == '0' { last -= 1; }
        var j: i64 = 0;
        while j < last {
            out.push(digits[j]);
            j += 1;
        }
    }
    out
}

fn format_price_buf(v: f64) -> u8[>..] {
    format_num_buf(v)
}

fn parse_f64_simple(s: const u8[:]) -> f64, bool {
    var i: i64 = 0;
    while i < s.len && (s[i] == ' ' || s[i] == '\t') { i += 1; }
    if i >= s.len { return 0.0, false; }
    var neg = false;
    if s[i] == '-' { neg = true; i += 1; }
    else if s[i] == '+' { i += 1; }
    var has_digit = false;
    var int_part: f64 = 0.0;
    while i < s.len && s[i] >= '0' && s[i] <= '9' {
        has_digit = true;
        int_part = int_part * 10.0 + (s[i] - '0');
        i += 1;
    }
    var frac_part: f64 = 0.0;
    var frac_div: f64 = 1.0;
    if i < s.len && s[i] == '.' {
        i += 1;
        while i < s.len && s[i] >= '0' && s[i] <= '9' {
            has_digit = true;
            frac_div *= 10.0;
            frac_part += (s[i] - '0') / frac_div;
            i += 1;
        }
    }
    while i < s.len && (s[i] == ' ' || s[i] == '\t') { i += 1; }
    if !has_digit || i < s.len { return 0.0, false; }
    let res = int_part + frac_part;
    return (if neg { -res } else { res }), true;
}

fn snap_to_grid(min_v: f64, max_v: f64, step: f64, n_in: f64) -> f64 {
    let steps = round((n_in - min_v) / step);
    let raw = clamp(min_v + steps * step, min_v, max_v);
    var snapped = round(raw * 100000000.0) / 100000000.0;
    if abs(snapped) < 0.000000005 { snapped = 0.0; }
    snapped
}

fn set_description(nf: NumberField&, text: const u8[:]) {
    nf.help.resize(0);
    var n = min(text.len, 256);
    while n > 0 && n < text.len && (text[n] & 0xc0) == 0x80 { n -= 1; }
    if n > 0 { nf.help.append(text[0..n]); }
}

fn new(
    id_str: const u8[:],
    label: const u8[:],
    value: f64,
    min_val: f64,
    max_val: f64,
    step: f64,
) -> NumberField {
    var lo = if is_finite(min_val) { min_val } else { 0.0 };
    var hi = if is_finite(max_val) { max_val } else { lo };
    if lo > hi {
        let tmp = lo;
        lo = hi;
        hi = tmp;
    }
    let clean_step = if is_finite(step) && step > 0.0 { step } else { 1.0 };
    let safe_val = if is_finite(value) { value } else { lo };
    let snapped = snap_to_grid(lo, hi, clean_step, safe_val);
    var nf = NumberField {
        id_str: id_str,
        label: label,
        min_val: lo,
        max_val: hi,
        step: clean_step,
        value: snapped,
        edit: kui::editor_new(str(id_str, "-edit"), kui::InputMode.Single, ""),
        rolling: kui::rolling_value_new(),
        ..
    };
    let s = format_num_buf(snapped);
    nf.edit.set_text(s);
    nf
}

fn with_suffix(nf: NumberField, s: const u8[:]) -> NumberField {
    var out = nf;
    out.suffix = s;
    out
}

fn with_description(nf: NumberField, s: const u8[:]) -> NumberField {
    var out = nf;
    out.set_description(s);
    out
}

fn value(nf: const NumberField&) -> f64 {
    nf.value
}

fn set_value(nf: NumberField&, n_in: f64, now: f64) -> bool {
    if !is_finite(n_in) {
        let s = format_num_buf(nf.value);
        nf.edit.set_text(s);
        return false;
    }
    if n_in < nf.min_val || n_in > nf.max_val {
        nf.limit_at = now;
        nf.direction = if n_in > nf.max_val { 1.0 } else { -1.0 };
    }
    let snapped = snap_to_grid(nf.min_val, nf.max_val, nf.step, n_in);
    var changed = false;
    if abs(nf.value - snapped) > 0.000000005 {
        nf.direction = if snapped > nf.value { 1.0 } else { -1.0 };
        nf.value = snapped;
        changed = true;
    }
    let s = format_num_buf(nf.value);
    nf.edit.set_text(s);
    changed
}

fn commit_draft(nf: NumberField&, now: f64) -> bool {
    let parsed, ok = parse_f64_simple(nf.edit.text_value());
    if ok {
        return nf.set_value(parsed, now);
    }
    let s = format_num_buf(nf.value);
    nf.edit.set_text(s);
    false
}

fn render(nf: NumberField&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let base = kui_ui::eid_hash(nf.id_str);
    let dec_id = kui_ui::eid_child(base, "step-0");
    let inc_id = kui_ui::eid_child(base, "step-2");
    if nf.edit.id == 0 {
        nf.edit.id = kui_ui::eid_hash(str(nf.id_str, "-edit"));
    }
    var changed = false;

    // Keyboard increments when the number field or its editor is focused
    if ui.is_focused(base) || ui.is_focused(nf.edit.id) {
        if ui.key_pressed_named("Up") {
            if nf.set_value(nf.value + nf.step, now) { changed = true; }
        } else if ui.key_pressed_named("Down") {
            if nf.set_value(nf.value - nf.step, now) { changed = true; }
        } else if ui.key_pressed_named("Home") {
            if nf.set_value(nf.min_val, now) { changed = true; }
        } else if ui.key_pressed_named("End") {
            if nf.set_value(nf.max_val, now) { changed = true; }
        }
    }

    // Step on MouseDown + keyboard activation ONLY (never on pointer MouseUp — eliminates double-step!)
    let dec_b = ui.bounds_of(dec_id);
    let inc_b = ui.bounds_of(inc_id);
    let dec_down = (dec_b.size.width > 0.0 && ui.mouse_down_in(dec_b)) || ui.was_clicked_keyboard(dec_id);
    let inc_down = (inc_b.size.width > 0.0 && ui.mouse_down_in(inc_b)) || ui.was_clicked_keyboard(inc_id);
    if dec_down {
        if nf.set_value(nf.value - nf.step, now) { changed = true; }
    }
    if inc_down {
        if nf.set_value(nf.value + nf.step, now) { changed = true; }
    }

    // Hold-to-repeat acceleration when pointer remains pressed on stepper
    let dec_held = ui.is_pressed(dec_id) && ui.mouse_down_left;
    let inc_held = ui.is_pressed(inc_id) && ui.mouse_down_left;
    if dec_held || inc_held {
        let plus = inc_held;
        if !nf.hold.active || nf.hold.plus != plus {
            nf.hold.active = true;
            nf.hold.plus = plus;
            nf.hold.started_at = now;
            nf.hold.next_at = 0.40;
            nf.hold.count = 0;
        } else {
            let elapsed = now - nf.hold.started_at;
            if elapsed >= nf.hold.next_at {
                let delta = if plus { nf.step } else { -nf.step };
                if nf.set_value(nf.value + delta, now) { changed = true; }
                nf.hold.count += 1;
                var interval: f64 = 0.150;
                var ci: i64 = 0;
                while ci < nf.hold.count { interval *= 0.86; ci += 1; }
                if interval < 0.040 { interval = 0.040; }
                nf.hold.next_at = elapsed + interval;
            }
        }
        ui.request_animation_frame();
    } else {
        nf.hold.active = false;
    }

    // Handle direct text entry: commit on Submit & Blur, revert on Cancel, snap on grid during typing
    let ed_ev = nf.edit.handle_input(ui);
    if ed_ev == kui::EditEvent.Submitted || ed_ev == kui::EditEvent.Blurred {
        if nf.commit_draft(now) { changed = true; }
    } else if ed_ev == kui::EditEvent.Cancelled {
        let s = format_num_buf(nf.value);
        nf.edit.set_text(s);
    } else if ed_ev == kui::EditEvent.Changed {
        let parsed, ok = parse_f64_simple(nf.edit.text_value());
        if ok && parsed >= nf.min_val && parsed <= nf.max_val {
            let snapped = snap_to_grid(nf.min_val, nf.max_val, nf.step, parsed);
            if abs(parsed - snapped) < 0.000001 && abs(nf.value - snapped) > 0.000000005 {
                nf.direction = if snapped > nf.value { 1.0 } else { -1.0 };
                nf.value = snapped;
                changed = true;
            }
        }
    }

    // Limit bump animation (honors both disabled_motion() and ui.reduced_motion)
    let limit_age: f32 = if rm { 1.0 } else { (now - nf.limit_at) as f32 };
    let bump: f32 = if limit_age >= 0.0 && limit_age < 0.32 {
        ui.request_animation_frame();
        limit_age / 0.32
    } else {
        1.0
    };
    let bump_y: f32 = if bump < 1.0 {
        -nf.direction * sin(bump * PI) * 2.5
    } else {
        0.0
    };

    let dec_enabled = nf.value > nf.min_val;
    let inc_enabled = nf.value < nf.max_val;
    let dec_lbl = kui::tr(ui, "Decrease", "减少");
    let inc_lbl = kui::tr(ui, "Increase", "增加");
    let ed_focused = ui.is_focused(nf.edit.id);

    // Steppers always stay tab-stoppable so keyboard/pointer can feel limit bump (matches Rust form_chrome::glyph)
    var dec_btn = kui::form_glyph(ui, dec_id, dec_lbl, kui::Glyph.Minus).size(34.0);
    if !dec_enabled { dec_btn = dec_btn.opacity(0.32); }

    var inc_btn = kui::form_glyph(ui, inc_id, inc_lbl, kui::Glyph.Plus).size(34.0);
    if !inc_enabled { inc_btn = inc_btn.opacity(0.32); }

    let fmt_val = format_num_buf(nf.value);
    let draft_txt = nf.edit.text_value();
    let val_w = kui::label_advance(fmt_val, 14.0);
    let draft_w = kui::label_advance(draft_txt, 14.0);
    let slot_w = max(12.0, ceil(max(val_w, draft_w)) + 4.0);

    var center_val = kui_ui::div(ui);
    if ed_focused {
        // Sync rolling label snapshot silently so exiting edit mode doesn't replay an old roll
        let _ = kui::rolling_value_label(nf.rolling, ui, fmt_val, nf.direction);
        center_val = kui_ui::div(ui)
            .relative()
            .top(bump_y)
            .w(slot_w)
            .min_w(12.0)
            .h(28.0)
            .flex_row()
            .items_center()
            .justify_center()
            .child(
                kui::input_line_centered(
                    ui,
                    nf.edit,
                    "",
                    14.0,
                    28.0,
                    p.ink,
                    p.faint,
                    p.focus.opacity(0.22),
                ).aria_label(nf.label)
            );
    } else {
        center_val = kui_ui::div(ui)
            .id_u64(nf.edit.id)
            .role(kgpui::Role.TextInput)
            .aria_label(nf.label)
            .aria_value(fmt_val)
            .tab_index(0)
            .relative()
            .top(bump_y)
            .w(slot_w)
            .min_w(12.0)
            .h(28.0)
            .rounded(4.0)
            .flex_row()
            .items_center()
            .justify_center()
            .cursor_text()
            .focus_ring(p.focus)
            .text_size(14.0)
            .text_color(p.ink)
            .child(kui::rolling_value_label(nf.rolling, ui, fmt_val, nf.direction));
    }

    var mid_row = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_row()
        .items_center()
        .justify_center()
        .gap(3.0)
        .child(center_val);
    if nf.suffix.len > 0 {
        mid_row = mid_row.child(
            kui_ui::text_el(ui, nf.suffix)
                .text_size(14.0)
                .text_color(p.secondary)
                .whitespace_nowrap()
                .flex_none()
        );
    }

    let strip = kui_ui::div(ui)
        .w_full()
        .min_h(44.0)
        .p(3.0)
        .gap(2.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .child(dec_btn)
        .child(mid_row)
        .child(inc_btn);

    var root = kui::form_section(ui, 196.0)
        .id_u64(base)
        .child(
            kui_ui::text_el(ui, nf.label)
                .text_size(14.0).line_height(20.0)
                .text_color(p.ink)
        )
        .child(strip);
    if nf.help.len > 0 {
        root = root.child(kui::form_hint(ui, nf.help));
    }
    return root, changed;
}

var seats_demos: NumberField[24] = [NumberField { id_str: "number-seats", .. }; 24];
var passes_demos: NumberField[24] = [NumberField { id_str: "number-passes", .. }; 24];

fn build_seats_desc(ui: const kui_ui::Ui&, seats: f64) -> u8[>..] {
    let price = seats * 12.5;
    let price_str = format_price_buf(price);
    var out: u8[>..] = [];
    if ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese {
        out.append("每月 ");
        out.append(price_str);
        out.append(" 美元，按月计费");
    } else {
        out.append("$");
        out.append(price_str);
        out.append(" per month, billed monthly");
    }
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = max(0, min(23, ui.preview_slot));
    let g_seats .= seats_demos[slot];
    let g_passes .= passes_demos[slot];

    if ui.begin_demo("demo:number_field:session") {
        g_seats = new("number-seats", "Seats", 8.0, 1.0, 100.0, 1.0);
        g_passes = new("number-passes", "Guest passes", 1.0, 0.0, 3.0, 1.0);
    }
    g_seats.label = kui::tr(ui, "Seats", "席位");
    g_seats.suffix = kui::tr(ui, "seats", "席位");
    g_passes.label = kui::tr(ui, "Guest passes", "访客通行证");
    g_passes.set_description(kui::tr(
        ui,
        "$4 each, up to 3 per workspace",
        "每份 4 美元，每个工作区最多 3 份",
    ));

    let desc_before = build_seats_desc(ui, g_seats.value);
    g_seats.set_description(desc_before);

    let seats_el, seats_changed = g_seats.render(ui);
    if seats_changed {
        let desc_after = build_seats_desc(ui, g_seats.value);
        g_seats.set_description(desc_after);
        ui.request_animation_frame();
    }
    let passes_el, _ = g_passes.render(ui);

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .justify_center()
        .gap(16.0)
        .child(seats_el)
        .child(passes_el)
}
