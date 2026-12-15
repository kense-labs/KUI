// ScrubInput — Compact numeric input with horizontal drag-to-scrub, multiplier badge, arithmetic expressions,
// unit suffix parsing & cycling, snappy elastic strain, and live canvas artboard.
// Source-to-source pure-K translation of KUI registry/src/components/scrub_input.rs and apps/story/src/extra_story/inputs.rs.

namespace kui_scrub_input;

import std;
import math;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.draw;
import engine.path;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.editor;

struct ScrubChanged {
    changed: bool = false,
    value: f64 = 0.0,
}

struct ScrubCommitted {
    committed: bool = false,
    value: f64 = 0.0,
}

struct ScrubUnitChanged {
    changed: bool = false,
    unit: u8[..16] = [],
}

struct UnitTag {
    text: u8[..16] = [],
}

fn make_unit_tag(s: const u8[:]) -> UnitTag {
    var t = UnitTag {};
    let n = min(s.len, 16);
    if n > 0 { t.text.append(s[0..n]); }
    t
}

struct ScrubInput {
    id_str: const u8[:],
    label_en: const u8[:] = "",
    label_zh: const u8[:] = "",
    unit_idx: i64 = 0,
    units: UnitTag[..8] = [],
    min_val: f64 = 0.0,
    max_val: f64 = 100.0,
    step: f64 = 1.0,
    val: f64 = 50.0,
    default_value: f64 = 50.0,
    editor: kui::Editor = kui::Editor { id: 0, .. },
    dragging: bool = false,
    drag_moved: bool = false,
    drag_prev_x: f32 = 0.0,
    drag_raw: f64 = 50.0,
    drag_original: f64 = 50.0,
    drag_factor: f64 = 1.0,
    strain: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    wrap: bool = false,
    disabled: bool = false,
    last_changed: ScrubChanged = ScrubChanged {},
    last_committed: ScrubCommitted = ScrubCommitted {},
    last_unit_changed: ScrubUnitChanged = ScrubUnitChanged {},
}

struct ExprParser {
    text: const u8[:],
    i: i64 = 0,
    depth: i64 = 0,
}

fn is_ws(c: u8) -> bool {
    c == ' ' || c == '\t' || c == '\r' || c == '\n' || c == 12
}

fn ws(ep: ExprParser&) {
    while ep.i < ep.text.len && is_ws(ep.text[ep.i]) {
        ep.i += 1;
    }
}

fn eat(ep: ExprParser&, c: u8) -> bool {
    ep.ws();
    if ep.i < ep.text.len && ep.text[ep.i] == c {
        ep.i += 1;
        return true;
    }
    false
}

fn parse_num(ep: ExprParser&) -> f64, bool {
    ep.ws();
    var digits: i64 = 0;
    var int_p: f64 = 0.0;
    var frac_p: f64 = 0.0;
    var frac_d: f64 = 1.0;
    var in_frac = false;
    while ep.i < ep.text.len {
        let ch = ep.text[ep.i];
        if ch >= '0' && ch <= '9' {
            digits += 1;
            if in_frac {
                frac_d *= 10.0;
                frac_p += (ch - '0') / frac_d;
            } else {
                int_p = int_p * 10.0 + (ch - '0');
            }
            ep.i += 1;
        } else if ch == '.' || ch == ',' {
            if in_frac { return 0.0, false; }
            in_frac = true;
            ep.i += 1;
        } else {
            break;
        }
    }
    if digits == 0 { return 0.0, false; }
    return int_p + frac_p, true;
}

recursive fn parse_expr_rec(ep: ExprParser&) -> f64, bool {
    let v, ok = parse_term_rec(ep);
    if !ok { return 0.0, false; }
    var acc = v;
    while true {
        if ep.eat('+') {
            let rhs, ok2 = parse_term_rec(ep);
            if !ok2 { return 0.0, false; }
            acc += rhs;
        } else if ep.eat('-') {
            let rhs, ok2 = parse_term_rec(ep);
            if !ok2 { return 0.0, false; }
            acc -= rhs;
        } else {
            return acc, true;
        }
    }
    return acc, true;
}

recursive fn parse_term_rec(ep: ExprParser&) -> f64, bool {
    let v, ok = parse_atom_rec(ep);
    if !ok { return 0.0, false; }
    var acc = v;
    while true {
        if ep.eat('*') {
            let rhs, ok2 = parse_atom_rec(ep);
            if !ok2 { return 0.0, false; }
            acc *= rhs;
        } else if ep.eat('/') {
            let rhs, ok2 = parse_atom_rec(ep);
            if !ok2 || rhs == 0.0 { return 0.0, false; }
            acc /= rhs;
        } else {
            return acc, true;
        }
    }
    return acc, true;
}

recursive fn parse_atom_rec(ep: ExprParser&) -> f64, bool {
    if ep.eat('+') {
        return parse_atom_rec(ep);
    }
    if ep.eat('-') {
        let v, ok = parse_atom_rec(ep);
        return -v, ok;
    }
    if ep.eat('(') {
        if ep.depth >= 32 { return 0.0, false; }
        ep.depth += 1;
        let v, ok = parse_expr_rec(ep);
        ep.depth -= 1;
        if !ok || !ep.eat(')') { return 0.0, false; }
        return v, true;
    }
    parse_num(ep)
}

fn parse_expression(text: const u8[:]) -> f64, bool {
    if text.len == 0 || text.len > 128 { return 0.0, false; }
    var ep = ExprParser { text: text, i: 0, depth: 0 };
    let v, ok = parse_expr_rec(ep);
    if !ok { return 0.0, false; }
    ep.ws();
    if ep.i != text.len || !is_finite(v) { return 0.0, false; }
    return v, true;
}

// Full-precision formatter preserving 0.01 / fine-scrub decimals without rounding away precision.
fn format_scrub_val(v_in: f64) -> u8[..32] {
    var out: u8[..32] = [];
    if !is_finite(v_in) {
        out.append("0");
        return out;
    }
    let clean = round(v_in * 100000000.0) / 100000000.0;
    let v = if abs(clean) < 0.000000005 { 0.0 } else { clean };
    let r = round(v);
    if abs(v - r) < 0.00000005 {
        format(out, r as i64);
        return out;
    }
    if v < 0.0 { out.push('-'); }
    let a = abs(v);
    let ip = floor(a) as i64;
    format(out, ip);
    let frac = round((a - ip) * 1000000.0) as i64;
    if frac > 0 {
        out.push('.');
        var digits: u8[6] = ['0'; 6];
        var rem = frac;
        var k: i64 = 5;
        while k >= 0 {
            digits[k] = ('0' + (rem % 10)) as u8;
            rem /= 10;
            k -= 1;
        }
        var last: i64 = 5;
        while last > 0 && digits[last] == '0' { last -= 1; }
        var j: i64 = 0;
        while j <= last && out.len < 32 {
            out.push(digits[j]);
            j += 1;
        }
    }
    out
}

fn current_unit(si: const ScrubInput&) -> const u8[:] {
    if si.unit_idx >= 0 && si.unit_idx < si.units.len {
        return si.units[si.unit_idx].text;
    }
    if si.units.len > 0 { return si.units[0].text; }
    ""
}

fn value(si: const ScrubInput&) -> f64 { si.val }
fn unit(si: const ScrubInput&) -> const u8[:] { si.current_unit() }

fn set_at_step(si: ScrubInput&, raw: f64, step: f64) -> bool {
    if !is_finite(raw) { return false; }
    var v = raw;
    let span = si.max_val - si.min_val;
    if si.wrap && span > 0.0 {
        v = si.min_val + (v - si.min_val) - floor((v - si.min_val) / span) * span;
    } else {
        v = clamp(v, si.min_val, si.max_val);
    }
    let st = if is_finite(step) && step > 0.0 { step } else { 1.0 };
    var snapped = clamp(si.min_val + round((v - si.min_val) / st) * st, si.min_val, si.max_val);
    if si.wrap && span > 0.0 && snapped >= si.max_val {
        snapped = si.min_val;
    }
    snapped = round(snapped * 100000000.0) / 100000000.0;
    let changed = abs(snapped - si.val) > 0.00000001;
    si.val = snapped;
    si.editor.set_text(format_scrub_val(snapped));
    if changed {
        si.last_changed = ScrubChanged { changed: true, value: snapped };
    }
    changed
}

fn set_value(si: ScrubInput&, v: f64) {
    let _ = si.set_at_step(v, si.step);
}

fn set_disabled(si: ScrubInput&, disabled: bool) {
    si.disabled = disabled;
    si.editor.disabled = disabled;
    if disabled && si.dragging {
        si.dragging = false;
        si.drag_factor = 1.0;
        si.strain.reset(0.0);
    }
}

fn new(id_str: const u8[:], label: const u8[:], lo: f64, hi: f64, step: f64, val: f64, unit_str: const u8[:] = "") -> ScrubInput {
    let valid_b = is_finite(lo) && is_finite(hi) && lo < hi;
    let mn = if valid_b { lo } else { 0.0 };
    let mx = if valid_b { hi } else { 100.0 };
    let st = if is_finite(step) && step > 0.0 { step } else { 1.0 };
    let init_v = if is_finite(val) { clamp(val, mn, mx) } else { mn };
    var us: UnitTag[..8] = [];
    if unit_str.len > 0 { us.push(make_unit_tag(unit_str)); }
    var si = ScrubInput {
        id_str: id_str,
        label_en: label,
        label_zh: label,
        unit_idx: 0,
        units: us,
        min_val: mn,
        max_val: mx,
        step: st,
        val: init_v,
        default_value: init_v,
        editor: kui::editor_new(str(id_str, "-ed"), kui::InputMode.Single, ""),
        dragging: false,
        drag_moved: false,
        drag_prev_x: 0.0,
        drag_raw: init_v,
        drag_original: init_v,
        drag_factor: 1.0,
        strain: kui_ui::slide_snappy(0.0),
        wrap: false,
        disabled: false,
        last_changed: ScrubChanged {},
        last_committed: ScrubCommitted {},
        last_unit_changed: ScrubUnitChanged {},
    };
    si.editor.set_text(format_scrub_val(si.val));
    si
}

fn with_wrap(si: ScrubInput, wrap: bool) -> ScrubInput {
    ScrubInput { wrap: wrap, ..si }
}

fn with_units(si: ScrubInput, list: const (const u8[:])[:]) -> ScrubInput {
    var out = si;
    out.units.resize(0);
    var i: i64 = 0;
    while i < list.len && out.units.len < 8 {
        if list[i].len > 0 { out.units.push(make_unit_tag(list[i])); }
        i += 1;
    }
    out.unit_idx = 0;
    out
}

fn make_scrub(id_str: const u8[:], en: const u8[:], zh: const u8[:], lo: f64, hi: f64, step: f64, val: f64, u0: const u8[:], wrap: bool = false, u1: const u8[:] = "", ucount: i64 = 1) -> ScrubInput {
    var si = new(id_str, en, lo, hi, step, val, u0).with_wrap(wrap);
    si.label_zh = zh;
    if ucount > 1 && u1.len > 0 {
        si.units.push(make_unit_tag(u1));
    }
    si
}

fn ends_with_bytes(hay: const u8[:], suf: const u8[:]) -> bool {
    if suf.len == 0 || suf.len > hay.len { return false; }
    hay[(hay.len - suf.len)..hay.len] == suf
}

fn commit_editor_text(si: ScrubInput&) -> bool {
    let raw = trim(si.editor.text_value());
    var expr: const u8[:] = raw;
    var matched_unit: i64 = -1;

    var ui_idx: i64 = 0;
    while ui_idx < si.units.len {
        let u = si.units[ui_idx].text;
        if u.len > 0 && ends_with_bytes(raw, u) {
            expr = trim(raw[0..(raw.len - u.len)]);
            matched_unit = ui_idx;
            break;
        }
        if u[0..u.len] == "°" && ends_with_bytes(raw, "deg") {
            expr = trim(raw[0..(raw.len - 3)]);
            matched_unit = ui_idx;
            break;
        }
        ui_idx += 1;
    }

    let parsed, ok = parse_expression(expr);
    var changed = false;
    if ok {
        if matched_unit >= 0 && matched_unit != si.unit_idx {
            si.unit_idx = matched_unit;
            si.last_unit_changed = ScrubUnitChanged { changed: true, unit: si.units[matched_unit].text };
        }
        if si.set_at_step(parsed, si.step) { changed = true; }
    } else {
        si.editor.set_text(format_scrub_val(si.val));
    }
    si.last_committed = ScrubCommitted { committed: true, value: si.val };
    changed
}

fn render(si: ScrubInput&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(si.id_str);
    let handle_id = kui_ui::eid_child(base, "scrub-handle");
    let unit_id = kui_ui::eid_child(base, "scrub-unit");

    si.last_changed = ScrubChanged {};
    si.last_committed = ScrubCommitted {};
    si.last_unit_changed = ScrubUnitChanged {};
    var changed = false;

    // Unit cycling click
    if !si.disabled && si.units.len > 1 && ui.was_clicked(unit_id) {
        si.unit_idx = (si.unit_idx + 1) % si.units.len;
        si.last_unit_changed = ScrubUnitChanged { changed: true, unit: si.units[si.unit_idx].text };
    }

    if !si.disabled {
        if ui.double_clicked_eid == handle_id {
            if si.set_at_step(si.default_value, si.step) { changed = true; }
            si.last_committed = ScrubCommitted { committed: true, value: si.val };
        }

        // Direct event-driven horizontal drag-to-scrub on label handle with cancel support
        let hb = ui.bounds_of(handle_id);
        var ei: i64 = 0;
        while ei < ui.events.len {
            let uev = ui.events[ei];
            if uev.kind == kui_ui::UiEventKind.MouseDown && uev.button == 1 {
                if hb.size.width > 1.0 && hb.contains(kui_ui::point(uev.x, uev.y)) {
                    si.dragging = true;
                    si.drag_moved = false;
                    si.drag_prev_x = uev.x;
                    si.drag_raw = si.val;
                    si.drag_original = si.val;
                    si.drag_factor = if uev.shift { 10.0 } else if uev.alt { 0.1 } else { 1.0 };
                }
            } else if uev.kind == kui_ui::UiEventKind.MouseMove && si.dragging {
                let dx = uev.x - si.drag_prev_x;
                if abs(dx) > 0.1 {
                    si.drag_moved = true;
                    let factor: f64 = if uev.shift { 10.0 } else if uev.alt { 0.1 } else { 1.0 };
                    si.drag_factor = factor;
                    si.drag_raw = si.drag_raw + dx * si.step * factor * 0.5;
                    si.drag_prev_x = uev.x;
                    if !si.wrap && !rm {
                        let over = (si.drag_raw - clamp(si.drag_raw, si.min_val, si.max_val)) / si.step;
                        if abs(over) > 0.01 {
                            let sgn: f32 = if over > 0.0 { 1.0 } else { -1.0 };
                            let s_px = sgn * 12.0 * (1.0 - exp((-abs(over) / 10.0) as f32));
                            si.strain.reset(s_px);
                        } else {
                            si.strain.reset(0.0);
                        }
                    } else {
                        si.strain.reset(0.0);
                    }
                    if si.set_at_step(si.drag_raw, si.step * factor) { changed = true; }
                }
            } else if ((uev.kind == kui_ui::UiEventKind.MouseUp && uev.button == 1) || uev.cancelled) && si.dragging {
                let moved = si.drag_moved;
                si.dragging = false;
                si.drag_factor = 1.0;
                si.strain.duration(0.0, 0.34, rm);
                if uev.cancelled {
                    let _ = si.set_at_step(si.drag_original, si.step);
                } else if !moved {
                    // Single-click handle focuses editor
                    ui.set_focus(si.editor.id, false);
                    si.editor.select_all = true;
                } else {
                    si.last_committed = ScrubCommitted { committed: true, value: si.val };
                }
            }
            ei += 1;
        }

        // Keyboard Up/Down stepping when editor focused (ignoring Ctrl/Meta modifiers)
        if ui.is_focused(si.editor.id) {
            var ki: i64 = 0;
            while ki < ui.events.len {
                let kev = ui.events[ki];
                if kev.kind == kui_ui::UiEventKind.KeyDown && !kev.ctrl && !kev.meta {
                    let k = ui.event_key_name(kev);
                    if k == "Up" || k == "Down" {
                        let factor: f64 = if kev.shift { 10.0 } else if kev.alt { 0.1 } else { 1.0 };
                        let dir: f64 = if k == "Down" { -1.0 } else { 1.0 };
                        if si.set_at_step(si.val + si.step * factor * dir, si.step * factor) {
                            changed = true;
                        }
                        si.last_committed = ScrubCommitted { committed: true, value: si.val };
                    }
                }
                ki += 1;
            }
        }

        si.editor.disabled = false;
        let eev = si.editor.handle_input(ui);
        if eev == kui::EditEvent.Submitted || eev == kui::EditEvent.Blurred {
            if si.commit_editor_text() { changed = true; }
        } else if eev == kui::EditEvent.Cancelled {
            si.editor.set_text(format_scrub_val(si.val));
        }
    } else if si.dragging {
        si.dragging = false;
        si.drag_factor = 1.0;
        si.strain.reset(0.0);
    }

    if !si.dragging {
        si.strain.duration(0.0, 0.34, rm);
    }
    let strain_px, strain_act = si.strain.value(rm);
    if strain_act && !rm { ui.request_animation_frame(); }

    let focused = ui.is_focused(si.editor.id);
    let fill_frac: f32 = if si.max_val > si.min_val {
        kui_ui::clamp01(((si.val - si.min_val) / (si.max_val - si.min_val)) as f32)
    } else {
        0.0
    };
    let lbl = kui::tr(ui, si.label_en, si.label_zh);
    let unit_str = si.current_unit();
    let handle_hov = !si.disabled && ui.is_hovered(handle_id);
    let unit_hov = !si.disabled && ui.is_hovered(unit_id);

    let handle = kui_ui::div(ui)
        .id_u64(handle_id)
        .role(kgpui::Role.Button)
        .aria_label(lbl)
        .tab_index(-1)
        .flex_none()
        .h_full()
        .min_w(30.0)
        .pl(10.0)
        .pr(4.0)
        .cursor_ew_resize()
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, lbl)
                .text_size(14.0).font_medium()
                .text_color(if si.dragging || handle_hov { p.ink } else { p.secondary })
                .whitespace_nowrap()
        );

    let ed_el = kui_ui::div(ui)
        .flex_1().min_w(0.0).h_full().px_pad(4.0)
        .flex_row().items_center()
        .child(kui::input_line(ui, si.editor, "", 14.0, 22.0, p.ink, p.faint, p.bright.opacity(0.18)));

    let unit_el = if si.units.len > 1 && !si.disabled {
        kui_ui::div(ui)
            .id_u64(unit_id)
            .role(kgpui::Role.Button)
            .aria_label(str(kui::tr(ui, "Change unit", "切换单位"), ": ", unit_str))
            .tab_index(0)
            .flex_none()
            .mr(10.0)
            .min_w(18.0)
            .h(22.0)
            .px_pad(4.0)
            .rounded(r)
            .hover_bg(p.hover)
            .cursor_pointer()
            .focus_ring(p.focus)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui_ui::text_el(ui, unit_str).text_size(12.0).text_color(if unit_hov { p.ink } else { p.faint }).whitespace_nowrap())
    } else if unit_str.len > 0 {
        kui_ui::div(ui)
            .flex_none()
            .px_pad(10.0)
            .flex_row()
            .items_center()
            .child(kui_ui::text_el(ui, unit_str).text_size(12.0).text_color(p.faint).whitespace_nowrap())
    } else {
        kui_ui::div(ui).w(6.0).flex_none()
    };

    var box_el = kui_ui::div(ui)
        .id_u64(base)
        .relative()
        .left(if rm { 0.0 } else { strain_px })
        .w_full()
        .h(36.0)
        .rounded(r)
        .border_1()
        .border_color(if focused || si.dragging { p.faint } else { p.line.opacity(0.0) })
        .bg(if focused { p.panel } else { p.tray })
        .flex_row()
        .items_center()
        .child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .rounded(r)
                .overflow_hidden()
                .child(kui_ui::div(ui).h_full().w_pct(fill_frac).bg(p.ink.opacity(if si.dragging { 0.10 } else { 0.06 })))
        )
        .child(handle)
        .child(ed_el)
        .child(unit_el);

    // Floating multiplier badge when scrubbing with Shift (10×) or Alt (0.1×)
    if si.dragging && abs(si.drag_factor - 1.0) > 0.05 {
        let mult_txt: const u8[:] = if si.drag_factor > 1.0 { "10×" } else { "0.1×" };
        box_el = box_el.child(
            kui_ui::div(ui)
                .absolute()
                .overlay()
                .bottom(42.0)
                .left(6.0)
                .px_pad(7.0)
                .py_pad(2.0)
                .rounded_full()
                .bg(p.ink)
                .child(kui_ui::text_el(ui, mult_txt).text_size(12.0).line_height(16.0).font_medium().text_color(p.panel).whitespace_nowrap())
        );
    }

    if si.disabled { box_el = box_el.opacity(0.5); }
    return box_el, changed;
}

fn render_artboard_canvas(ui: kui_ui::Ui&, bw: f32, bh: f32, w_val: f64, h_val: f64, rot_val: f64, op_val: f64, p: kui::Paint) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    // Dot grid background
    var y: f32 = 14.0;
    while y < bh - 8.0 {
        var x: f32 = 14.0;
        while x < bw - 8.0 {
            pb.reset();
            pb.add_rect(x, y, 1.5, 1.5);
            pb.fill_into(dl, p.faint.opacity(0.24));
            x += 16.0;
        }
        y += 16.0;
    }

    let art_w = clamp((w_val as f32) * 0.64, 32.0, 188.0);
    let art_h = clamp((h_val as f32) * 0.64, 32.0, 148.0);
    let angle = radians(rot_val as f32);
    let alpha = clamp((op_val as f32) / 100.0, 0.1, 1.0);
    let cx = bw * 0.5;
    let cy = bh * 0.5;
    let sa = sin(angle);
    let ca = cos(angle);
    let hw = art_w * 0.5;
    let hh = art_h * 0.5;

    let rx: f32[4] = [-hw, hw, hw, -hw];
    let ry: f32[4] = [-hh, -hh, hh, hh];
    var c_pts: kgpui::Point[4] = [kgpui::Point { .. }, kgpui::Point { .. }, kgpui::Point { .. }, kgpui::Point { .. }];
    for i in 0..4 {
        c_pts[i] = kui_ui::point(cx + rx[i] * ca - ry[i] * sa, cy + rx[i] * sa + ry[i] * ca);
    }

    pb.reset();
    pb.move_to(c_pts[0]);
    for i in 1..4 { pb.line_to(c_pts[i]); }
    pb.close();
    pb.fill_into(dl, kui_ui::rgb(0x3b82f6).opacity(0.18 * alpha));

    pb.reset();
    for i in 0..4 {
        let ix = rx[i] * 0.58;
        let iy = ry[i] * 0.42;
        let pt = kui_ui::point(cx + ix * ca - iy * sa, cy + ix * sa + iy * ca);
        if i == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
    }
    pb.close();
    pb.fill_into(dl, kui_ui::rgb(0x6366f1).opacity(0.55 * alpha));

    pb.reset();
    pb.move_to(c_pts[0]);
    for i in 1..4 { pb.line_to(c_pts[i]); }
    pb.close();
    pb.stroke_into(dl, 1.25, p.ink.opacity(0.65 * alpha), true);

    for i in 0..4 {
        let pt = c_pts[i];
        pb.reset();
        pb.add_rect(pt.x - 3.0, pt.y - 3.0, 6.0, 6.0);
        pb.fill_into(dl, p.panel);
        pb.stroke_into(dl, 1.2, p.ink.opacity(0.8), true);
    }

    kui_ui::canvas_el(ui, bw, bh, dl.vertices)
}

var g_w: ScrubInput = ScrubInput { id_str: "scrub-w", .. };
var g_h: ScrubInput = ScrubInput { id_str: "scrub-h", .. };
var g_rot: ScrubInput = ScrubInput { id_str: "scrub-rot", .. };
var g_op: ScrubInput = ScrubInput { id_str: "scrub-op", .. };

fn reset_all() {
    g_w = make_scrub("scrub-w", "W", "W", 48.0, 280.0, 1.0, 176.0, "px", false, "%", 2);
    g_h = make_scrub("scrub-h", "H", "H", 48.0, 220.0, 1.0, 120.0, "px");
    g_rot = make_scrub("scrub-rot", "Rotation", "旋转", 0.0, 360.0, 1.0, 12.0, "°", true);
    g_op = make_scrub("scrub-op", "Opacity", "不透明度", 10.0, 100.0, 1.0, 100.0, "%");
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    if ui.begin_demo("demo:scrub-input", false) {
        reset_all();
    }
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let reset_id = kui_ui::eid_hash("scrub-reset");
    if ui.was_clicked(reset_id) {
        reset_all();
    }

    let side_by_side = ui.viewport_w >= 500.0;
    let w_el, _ = g_w.render(ui);
    let h_el, _ = g_h.render(ui);
    let rot_el, _ = g_rot.render(ui);
    let op_el, _ = g_op.render(ui);

    let readout = str(round(g_w.val) as i64, " × ", round(g_h.val) as i64, " · ", round(g_rot.val) as i64, "°");
    let shell_w = min(552.0, max(280.0, ui.viewport_w - 24.0));
    let cw: f32 = if side_by_side { max(220.0, shell_w - 228.0) } else { shell_w };
    let ch: f32 = if side_by_side { 264.0 } else { 200.0 };

    let artboard = kui_ui::div(ui)
        .relative()
        .w(cw)
        .h(ch)
        .flex_none()
        .bg(p.stage.opacity(0.60))
        .child(render_artboard_canvas(ui, cw, ch, g_w.val, g_h.val, g_rot.val, g_op.val, p))
        .child(
            kui_ui::div(ui)
                .absolute().top(10.0).left(10.0)
                .px_pad(8.0).py_pad(3.0).rounded(r)
                .bg(p.panel.opacity(0.88)).border_1().border_color(p.line)
                .child(kui_ui::text_el(ui, readout).text_size(11.5).text_color(p.secondary).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui)
                .absolute().bottom(10.0).right(10.0)
                .id_u64(reset_id).role(kgpui::Role.Button).aria_label(kui::tr(ui, "Reset frame", "重置画框")).tab_index(0)
                .h(28.0).px_pad(9.0).rounded(r).bg(p.panel).border_1().border_color(p.line).hover_bg(p.hover).cursor_pointer().focus_ring(p.focus)
                .flex_row().items_center()
                .child(kui_ui::text_el(ui, kui::tr(ui, "Reset frame", "重置画框")).text_size(11.5).text_color(p.secondary).whitespace_nowrap())
        );

    var inspector = kui_ui::div(ui)
        .p(16.0)
        .gap(10.0)
        .flex_col()
        .justify_center()
        .child(kui_ui::text_el(ui, kui::tr(ui, "Frame properties", "图层属性")).text_size(13.0).font_semibold().text_color(p.ink))
        .child(w_el)
        .child(h_el)
        .child(rot_el)
        .child(op_el);
    if side_by_side {
        inspector = inspector.w(228.0).flex_none().border_l_1().border_color(p.line);
    } else {
        inspector = inspector.w_full().border_t_1().border_color(p.line);
    }

    var shell = kui_ui::div(ui)
        .w(shell_w)
        .max_w(552.0)
        .rounded(r)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .overflow_hidden()
        .child(artboard)
        .child(inspector);
    if side_by_side { shell = shell.flex_row().items_stretch(); } else { shell = shell.flex_col(); }

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .justify_center()
        .child(shell)
}
