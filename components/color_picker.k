// ColorPicker — Reusable HSV color picker with smooth linear-gradient SV & Hue planes,
// FormReveal morphing popover, Shift 0.10 / normal 0.01 keyboard stepping, 28px inline HEX editor,
// unlimited saved swatches, outside-click dismiss, and Escape refocus.
// Exact 1:1 port of KUI `registry/src/components/color_picker.rs` & `family_story/forms.rs`.

namespace kui_color_picker;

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
import primitives.editor;
import primitives.form_chrome;

struct ColorValue {
    rgb: u32 = 0x2f6bff,
}

struct ColorChanged {
    value: ColorValue = ColorValue {},
    changed: bool = false,
}

fn hex_nibble(n: u32) -> u8 {
    let v = n & 15;
    if v < 10 { (48 + v) as u8 } else { (65 + (v - 10)) as u8 }
}

fn format_hex(v: ColorValue) -> u8[>..] {
    var out: u8[>..] = [];
    out.push('#');
    let n = v.rgb & 0xFFFFFF;
    out.push(hex_nibble(n >> 20));
    out.push(hex_nibble(n >> 16));
    out.push(hex_nibble(n >> 12));
    out.push(hex_nibble(n >> 8));
    out.push(hex_nibble(n >> 4));
    out.push(hex_nibble(n));
    out
}

fn parse_hex_u32(s: const u8[:]) -> u32, bool {
    var start: i64 = 0;
    var end = s.len;
    while start < end && (s[start] == ' ' || s[start] == '\t') { start += 1; }
    while end > start && (s[end - 1] == ' ' || s[end - 1] == '\t') { end -= 1; }
    if start < end && s[start] == '#' { start += 1; }
    if end - start != 6 { return 0, false; }
    var acc: u32 = 0;
    var i = start;
    while i < end {
        let ch = s[i];
        var d: u32 = 0;
        if ch >= '0' && ch <= '9' { d = ch - '0'; }
        else if ch >= 'a' && ch <= 'f' { d = (ch - 'a') + 10; }
        else if ch >= 'A' && ch <= 'F' { d = (ch - 'A') + 10; }
        else { return 0, false; }
        acc = (acc << 4) | d;
        i += 1;
    }
    return acc, true;
}

fn hsv_from_color(v: ColorValue) -> f32, f32, f32 {
    let n = v.rgb;
    let r: f32 = ((n >> 16) & 255) / 255.0;
    let g: f32 = ((n >> 8) & 255) / 255.0;
    let b: f32 = (n & 255) / 255.0;
    let hi = max(r, max(g, b));
    let lo = min(r, min(g, b));
    let d = hi - lo;
    var h: f32 = 0.0;
    if d > 0.00001 {
        if hi == r {
            h = (g - b) / d;
            if h < 0.0 { h += 6.0; }
        } else if hi == g {
            h = (b - r) / d + 2.0;
        } else {
            h = (r - g) / d + 4.0;
        }
    }
    let s: f32 = if hi <= 0.00001 { 0.0 } else { d / hi };
    return h / 6.0, s, hi;
}

fn rgb_from_hsv(h_in: f32, s_in: f32, v_in: f32) -> ColorValue {
    let h = kui_ui::clamp01(h_in);
    let s = kui_ui::clamp01(s_in);
    let v = kui_ui::clamp01(v_in);
    let i = floor(h * 6.0) as i64;
    let f = h * 6.0 - i;
    let a = v * (1.0 - s);
    let b = v * (1.0 - s * f);
    let c = v * (1.0 - s * (1.0 - f));
    var r: f32 = 0.0;
    var g: f32 = 0.0;
    var bl: f32 = 0.0;
    let sec = i % 6;
    if sec == 0 { r = v; g = c; bl = a; }
    else if sec == 1 { r = b; g = v; bl = a; }
    else if sec == 2 { r = a; g = v; bl = c; }
    else if sec == 3 { r = a; g = b; bl = v; }
    else if sec == 4 { r = c; g = a; bl = v; }
    else { r = v; g = a; bl = b; }
    let ri = max(0, min(255, round(r * 255.0) as i64)) as u32;
    let gi = max(0, min(255, round(g * 255.0) as i64)) as u32;
    let bi = max(0, min(255, round(bl * 255.0) as i64)) as u32;
    ColorValue { rgb: (ri << 16) | (gi << 8) | bi }
}

// Smooth hardware-interpolated linear-gradient SV square (white -> pure hue horizontally, transparent -> black vertically).
fn build_sv_gradient(ui: kui_ui::Ui&, hue: f32) -> kui_ui::El {
    let pure = kui_ui::rgb(rgb_from_hsv(hue, 1.0, 1.0).rgb);
    kui_ui::div(ui)
        .absolute()
        .inset_0()
        .child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .bg_gradient(kgpui::white(), pure, 0.0)
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .bg_gradient(kgpui::transparent_black(), kgpui::black(), PI * 0.5)
        )
}

// Smooth 6-stop hardware-interpolated linear-gradient Hue spectrum bar.
fn build_hue_gradient(ui: kui_ui::Ui&) -> kui_ui::El {
    let stops: u32[7] = [0xff0000, 0xffff00, 0x00ff00, 0x00ffff, 0x0000ff, 0xff00ff, 0xff0000];
    var bar = kui_ui::div(ui).absolute().inset_0().flex_row();
    var i: i64 = 0;
    while i < 6 {
        bar = bar.child(
            kui_ui::div(ui)
                .flex_1()
                .h_full()
                .bg_gradient(kui_ui::rgb(stops[i]), kui_ui::rgb(stops[i + 1]), 0.0)
        );
        i += 1;
    }
    bar
}

struct ColorPicker {
    id_str: const u8[:],
    label: const u8[:],
    h: f32 = 0.618,
    s: f32 = 0.816,
    v: f32 = 1.0,
    open: bool = false,
    hex_ed: kui::Editor = kui::Editor { id: 0, .. },
    reveal: kui::FormReveal = kui::FormReveal {},
    kh: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    ks: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    kv: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    knobs_init: bool = false,
    swatches: u32[..64] = [],
}

fn new(id: const u8[:], label: const u8[:], val: ColorValue) -> ColorPicker {
    let h, s, v = hsv_from_color(val);
    let base = kui_ui::eid_hash(id);
    var ed = kui::editor_new(str(id, "-hex"), kui::InputMode.InlineSingle, "#2F6BFF");
    ed.id = kui_ui::eid_child(base, "hex");
    ed.set_text(format_hex(val));
    ColorPicker {
        id_str: id,
        label: label,
        h: h,
        s: s,
        v: v,
        open: false,
        hex_ed: ed,
        reveal: kui::form_reveal_new(false, kui_ui::eid_child(base, "reveal")),
        kh: kui_ui::slide_snappy(h),
        ks: kui_ui::slide_snappy(s),
        kv: kui_ui::slide_snappy(v),
        knobs_init: true,
        swatches: [],
    }
}

fn with_swatches(cp: ColorPicker, colors: const u32[:]) -> ColorPicker {
    var out = cp;
    out.swatches.resize(0);
    var i: i64 = 0;
    while i < colors.len {
        let rgb = colors[i] & 0xFFFFFF;
        var dup = false;
        var j: i64 = 0;
        while j < out.swatches.len {
            if out.swatches[j] == rgb { dup = true; break; }
            j += 1;
        }
        if !dup && out.swatches.len < 64 { out.swatches.push(rgb); }
        i += 1;
    }
    out
}

fn value(cp: const ColorPicker&) -> ColorValue {
    rgb_from_hsv(cp.h, cp.s, cp.v)
}

fn set_value(cp: ColorPicker&, val: ColorValue) {
    let nh, ns, nv = hsv_from_color(val);
    cp.h = nh;
    cp.s = ns;
    cp.v = nv;
    cp.hex_ed.set_text_if_changed(format_hex(val));
}

fn render_event(cp: ColorPicker&, ui: kui_ui::Ui&) -> kui_ui::El, ColorChanged {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;

    let base = kui_ui::eid_hash(cp.id_str);
    let trig_id = kui_ui::eid_child(base, "trigger");
    let panel_id = kui_ui::eid_child(base, "panel");
    let sv_id = kui_ui::eid_child(base, "sv");
    let hue_id = kui_ui::eid_child(base, "hue");
    let hex_id = kui_ui::eid_child(base, "hex");
    let save_id = kui_ui::eid_child(base, "save");

    if cp.hex_ed.id == 0 {
        cp.hex_ed = kui::editor_new(str(cp.id_str, "-hex"), kui::InputMode.InlineSingle, "#2F6BFF");
        cp.hex_ed.id = hex_id;
        cp.hex_ed.set_text(format_hex(cp.value()));
    }
    if cp.reveal.panel_id == 0 {
        cp.reveal = kui::form_reveal_new(cp.open, kui_ui::eid_child(base, "reveal"));
    }
    if !cp.knobs_init {
        cp.kh.reset(cp.h);
        cp.ks.reset(cp.s);
        cp.kv.reset(cp.v);
        cp.knobs_init = true;
    }

    let before_rgb = cp.value().rgb;
    var changed = false;
    var color_edited = false;

    // Trigger click / outside-click close / Escape close with focus return
    if ui.was_clicked(trig_id) {
        cp.open = !cp.open;
    } else if cp.open {
        let tb = ui.bounds_of(trig_id);
        let pb = ui.bounds_of(panel_id);
        let has_b = (tb.size.width > 0.0 || tb.size.height > 0.0) || (pb.size.width > 0.0 || pb.size.height > 0.0);
        if has_b && ui.mouse_down_outside2(tb, pb) {
            cp.open = false;
        } else if ui.key_pressed_named("Escape") {
            cp.open = false;
            ui.set_focus(trig_id, true);
        }
    }

    if cp.open {
        // SV area click / drag
        let sv_b = ui.bounds_of(sv_id);
        let sv_drag = ui.mouse_down_left && ui.dragging_eid == sv_id;
        let sv_down = sv_b.size.width > 10.0 && sv_b.size.height > 10.0 && ui.mouse_down_in(sv_b);
        if (sv_drag || sv_down || ui.was_clicked(sv_id)) && sv_b.size.width > 10.0 && sv_b.size.height > 10.0 {
            cp.s = kui_ui::clamp01((ui.mouse_pos.x - sv_b.origin.x) / sv_b.size.width);
            cp.v = kui_ui::clamp01(1.0 - (ui.mouse_pos.y - sv_b.origin.y) / sv_b.size.height);
            color_edited = true;
        }
        if ui.is_focused(sv_id) {
            var ei: i64 = 0;
            while ei < ui.events.len {
                let ev = ui.events[ei];
                if ev.kind == kui_ui::UiEventKind.KeyDown {
                    let k = ui.event_key_name(ev);
                    let delta: f32 = if ev.shift { 0.10 } else { 0.01 };
                    if k == "Left" { cp.s = kui_ui::clamp01(cp.s - delta); color_edited = true; }
                    else if k == "Right" { cp.s = kui_ui::clamp01(cp.s + delta); color_edited = true; }
                    else if k == "Up" { cp.v = kui_ui::clamp01(cp.v + delta); color_edited = true; }
                    else if k == "Down" { cp.v = kui_ui::clamp01(cp.v - delta); color_edited = true; }
                }
                ei += 1;
            }
        }

        // Hue bar click / drag
        let hue_b = ui.bounds_of(hue_id);
        let hue_drag = ui.mouse_down_left && ui.dragging_eid == hue_id;
        let hue_down = hue_b.size.width > 10.0 && ui.mouse_down_in(hue_b);
        if (hue_drag || hue_down || ui.was_clicked(hue_id)) && hue_b.size.width > 10.0 {
            cp.h = kui_ui::clamp01((ui.mouse_pos.x - hue_b.origin.x) / hue_b.size.width);
            color_edited = true;
        }
        if ui.is_focused(hue_id) {
            var ei: i64 = 0;
            while ei < ui.events.len {
                let ev = ui.events[ei];
                if ev.kind == kui_ui::UiEventKind.KeyDown {
                    let k = ui.event_key_name(ev);
                    let delta: f32 = if ev.shift { 0.10 } else { 0.01 };
                    if k == "Left" || k == "Down" { cp.h = kui_ui::clamp01(cp.h - delta); color_edited = true; }
                    else if k == "Right" || k == "Up" { cp.h = kui_ui::clamp01(cp.h + delta); color_edited = true; }
                    else if k == "Home" { cp.h = 0.0; color_edited = true; }
                    else if k == "End" { cp.h = 1.0; color_edited = true; }
                }
                ei += 1;
            }
        }

        // Swatch clicks
        var si: i64 = 0;
        while si < cp.swatches.len {
            let sid = kui_ui::eid_index(kui_ui::eid_child(base, "sw"), si);
            if ui.was_clicked(sid) {
                let nh, ns, nv = hsv_from_color(ColorValue { rgb: cp.swatches[si] });
                cp.h = nh;
                cp.s = ns;
                cp.v = nv;
                color_edited = true;
                break;
            }
            si += 1;
        }

        // Unlimited "+ Swatch" save button
        if ui.was_clicked(save_id) {
            let cur_rgb = cp.value().rgb;
            var exists = false;
            var ei: i64 = 0;
            while ei < cp.swatches.len {
                if cp.swatches[ei] == cur_rgb { exists = true; break; }
                ei += 1;
            }
            if !exists && cp.swatches.len < 64 {
                cp.swatches.push(cur_rgb);
            }
        }

        // Inline HEX editor (no per-frame set_text wipe; commits on Submit & Blur!)
        let hex_ev = cp.hex_ed.handle_input(ui);
        if hex_ev == kui::EditEvent.Submitted || hex_ev == kui::EditEvent.Blurred {
            let parsed, ok = parse_hex_u32(cp.hex_ed.text_value());
            if ok {
                let nh, ns, nv = hsv_from_color(ColorValue { rgb: parsed });
                cp.h = nh;
                cp.s = ns;
                cp.v = nv;
                cp.hex_ed.set_text_if_changed(format_hex(ColorValue { rgb: parsed }));
            } else {
                cp.hex_ed.set_text(format_hex(cp.value()));
            }
        } else if hex_ev == kui::EditEvent.Cancelled {
            cp.hex_ed.set_text(format_hex(cp.value()));
            cp.open = false;
            ui.set_focus(trig_id, true);
        }
    }

    let final_val = cp.value();
    let final_hex = format_hex(final_val);
    if color_edited || !ui.is_focused(cp.hex_ed.id) {
        cp.hex_ed.set_text_if_changed(final_hex);
    }
    if final_val.rgb != before_rgb { changed = true; }

    // FormReveal open/close progress (0.42s enter / 0.40s exit) & spring-smoothed knobs (0.13s)
    let progress = cp.reveal.sample(ui, cp.open, 0.42, 0.40);
    cp.kh.duration(cp.h, 0.13, rm);
    cp.ks.duration(cp.s, 0.13, rm);
    cp.kv.duration(cp.v, 0.13, rm);
    let h_v, h_a = cp.kh.value(rm);
    let s_v, s_a = cp.ks.value(rm);
    let v_v, v_a = cp.kv.value(rm);
    let kh = kui_ui::clamp01(h_v);
    let ks = kui_ui::clamp01(s_v);
    let kv = kui_ui::clamp01(v_v);
    if h_a || s_a || v_a { ui.request_animation_frame(); }

    let avail_w = max(1.0, ui.viewport_w - 16.0);
    let panel_w = min(285.0, avail_w);
    let morph_w = min(140.0 + 145.0 * progress, avail_w);

    let trigger = kui::form_field(ui, trig_id, cp.label)
        .expanded(cp.open)
        .gap(8.0)
        .justify_start()
        .child(
            kui_ui::div(ui)
                .size(23.0)
                .flex_none()
                .rounded_full()
                .bg(kui_ui::rgb(final_val.rgb))
        )
        .child(
            kui::form_col(ui, 0.0)
                .child(kui_ui::text_el(ui, cp.label).text_size(14.0).line_height(18.0).text_color(p.ink).whitespace_nowrap())
                .child(kui_ui::text_el(ui, final_hex).text_size(12.0).line_height(16.0).font_mono().text_color(p.faint).whitespace_nowrap())
        );

    var root = kui::form_col(ui, 8.0)
        .id_u64(base)
        .w(max(140.0, morph_w))
        .max_w(avail_w)
        .items_start()
        .child(trigger);

    if cp.open || progress > 0.0 {
        let sv_h: f32 = 138.0;
        let sv_b_now = ui.bounds_of(sv_id);
        let sv_w = if sv_b_now.size.width > 10.0 { sv_b_now.size.width } else { max(100.0, panel_w - 18.0) };

        let sv_box = kui_ui::div(ui)
            .id_u64(sv_id)
            .role(kgpui::Role.Slider)
            .aria_label(kui::tr(ui, "Saturation and brightness", "饱和度和亮度"))
            .aria_value(final_hex)
            .tab_index(0)
            .relative()
            .w_full()
            .h(sv_h)
            .rounded(r)
            .overflow_hidden()
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(build_sv_gradient(ui, cp.h))
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .left(ks * sv_w - 6.0)
                    .top((1.0 - kv) * sv_h - 6.0)
                    .size(12.0)
                    .rounded_full()
                    .border_2()
                    .border_color(kgpui::white())
                    .shadow_sm()
            );

        let hue_h: f32 = 18.0;
        let hue_b_now = ui.bounds_of(hue_id);
        let hue_w = if hue_b_now.size.width > 10.0 { hue_b_now.size.width } else { max(100.0, panel_w - 18.0) };

        let hue_box = kui_ui::div(ui)
            .id_u64(hue_id)
            .role(kgpui::Role.Slider)
            .aria_label(kui::tr(ui, "Hue", "色相"))
            .aria_numeric_value(cp.h * 360.0)
            .aria_min_numeric_value(0.0)
            .aria_max_numeric_value(360.0)
            .tab_index(0)
            .relative()
            .w_full()
            .h(hue_h)
            .rounded(r)
            .overflow_hidden()
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(build_hue_gradient(ui))
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .left(kh * hue_w - 6.0)
                    .top(3.0)
                    .size(12.0)
                    .rounded_full()
                    .border_2()
                    .border_color(kgpui::white())
                    .shadow_sm()
            );

        let hex_box = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .h(28.0)
            .px_pad(8.0)
            .rounded(r)
            .bg(p.panel)
            .border_1()
            .border_color(if ui.is_focused(cp.hex_ed.id) { p.faint } else { p.line })
            .flex_row()
            .items_center()
            .child(
                kui::input_line(
                    ui,
                    cp.hex_ed,
                    "#2F6BFF",
                    13.0,
                    28.0,
                    p.ink,
                    p.faint,
                    p.focus.opacity(0.22),
                ).aria_label("HEX")
            );

        let hex_row = kui::form_row(ui, 8.0)
            .w_full()
            .child(kui_ui::text_el(ui, "HEX").text_size(12.0).font_mono().text_color(p.faint).flex_none())
            .child(hex_box);

        var sw_row = kui::form_row(ui, 6.0)
            .w_full()
            .flex_wrap();
        var si: i64 = 0;
        while si < cp.swatches.len {
            let col_u32 = cp.swatches[si];
            let sid = kui_ui::eid_index(kui_ui::eid_child(base, "sw"), si);
            sw_row = sw_row.child(
                kui_ui::div(ui)
                    .id_u64(sid)
                    .role(kgpui::Role.Button)
                    .aria_label(format_hex(ColorValue { rgb: col_u32 }))
                    .tab_index(0)
                    .size(24.0)
                    .flex_none()
                    .rounded(r)
                    .bg(kui_ui::rgb(col_u32))
                    .cursor_pointer()
                    .focus_ring(p.focus)
            );
            si += 1;
        }
        sw_row = sw_row.child(kui::form_button(ui, save_id, kui::tr(ui, "+ Swatch", "+ 色样")));

        let popover_body = kui::form_panel(ui)
            .id_u64(panel_id)
            .w(panel_w)
            .shadow_md()
            .child(sv_box)
            .child(hue_box)
            .child(hex_row)
            .child(sw_row);

        let wrapped = kui::form_reveal_wrap(cp.reveal, ui, popover_body, progress, cp.open, 260.0, 6.0)
            .w(morph_w);
        root = root.child(wrapped);
    }

    return root, ColorChanged { value: final_val, changed: changed };
}

fn render(cp: ColorPicker&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let el, ev = render_event(cp, ui);
    return el, ev.changed;
}

var cp_demos: ColorPicker[24] = [ColorPicker { id_str: "kui-color-picker", label: "Accent", .. }; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = max(0, min(23, ui.preview_slot));
    let cp .= cp_demos[slot];

    if ui.begin_demo("demo:color_picker:session") {
        let presets: u32[5] = [0x17171a, 0x2f6bff, 0x61af84, 0xf7af65, 0x9f72e5];
        cp = new("kui-color-picker", "Accent", ColorValue { rgb: 0x2f6bff })
            .with_swatches(presets);
    }
    cp.label = kui::tr(ui, "Accent", "强调色");
    let el, _ = cp.render(ui);
    el
}
