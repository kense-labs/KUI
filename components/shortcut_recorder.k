// ShortcutRecorder — Reusable shortcut recorder with Mod+Return/Mod+Space capture, live held-modifier
// keycap preview, Tab/blur auto-cancel, conflict resolution, 2px beveled keycaps, FormReveal status row,
// SegmentedControl platform switcher, preview_slot isolation, and live reference list feedback.
// Exact 1:1 port of KUI registry/src/components/shortcut_recorder.rs & family_story/forms/shortcuts.rs.

namespace kui_shortcut_recorder;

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
import primitives.form_chrome;
import primitives.form_choices;
import primitives.glyph;
import components.segmented_control;

enum ShortcutPlatform {
    Mac,
    Windows,
}

fn platform_detected() -> ShortcutPlatform {
    ShortcutPlatform.Mac
}

struct ShortcutBinding {
    name: const u8[:],
    chord: u8[..48] = [],
}

fn binding_new(name: const u8[:], chord: const u8[:]) -> ShortcutBinding {
    var b = ShortcutBinding { name: name, .. };
    let n = min(chord.len, 48);
    if n > 0 { b.chord.append(chord[0..n]); }
    b
}

struct ShortcutChanged {
    has_value: bool = false,
    chord: u8[..48] = [],
    changed: bool = false,
}

struct KeycapList {
    items: u8[..16][..8] = [],
}

struct StoredBinding {
    name: u8[..64] = [],
    chord: u8[..48] = [],
}

struct ShortcutRecorder {
    id_str: u8[..48] = [],
    label_en: u8[..64] = [],
    label_zh: u8[..64] = [],
    has_value: bool = false,
    value: u8[..48] = [],
    has_initial: bool = false,
    initial: u8[..48] = [],
    has_candidate: bool = false,
    candidate: u8[..48] = [],
    recording: bool = false,
    message_buf: u8[..96] = [],
    platform: ShortcutPlatform = ShortcutPlatform.Mac,
    listen_started_at: f64 = 0.0,
    caps_started_at: f64 = -10.0,
    prev_caps: KeycapList = KeycapList {},
    has_prev_caps: bool = false,
    held_ctrl: bool = false,
    held_alt: bool = false,
    held_shift: bool = false,
    held_meta: bool = false,
    status_reveal: kui::FormReveal = kui::FormReveal {},
    bindings: StoredBinding[..64] = [],
}

struct ShortcutDemo {
    fields: ShortcutRecorder[3] = [
        ShortcutRecorder {},
        ShortcutRecorder {},
        ShortcutRecorder {},
    ],
    platform: ShortcutPlatform = ShortcutPlatform.Mac,
    plat_offset: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    plat_has_offset: bool = false,
    plat_active: i64 = 0,
    values: u8[..48][9] = [[], [], [], [], [], [], [], [], []],
    search: kui::Editor = kui::Editor { id: 0, .. },
    opened: bool = false,
    held_ctrl: bool = false,
    held_alt: bool = false,
    held_shift: bool = false,
    held_meta: bool = false,
    matched_row: i64 = -1,
    matched_at: f64 = -10.0,
}

fn demo_field_ref(d: ShortcutDemo&, idx: i64) -> ShortcutRecorder& {
    let ci = max(0, min(2, idx));
    return d.fields[ci];
}

fn lower_ascii(c: u8) -> u8 {
    if c >= 'A' && c <= 'Z' { return c + 32; }
    c
}

fn upper_ascii(c: u8) -> u8 {
    if c >= 'a' && c <= 'z' { return c - 32; }
    c
}

fn eq_ci(a: const u8[:], b: const u8[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        if lower_ascii(a[i]) != lower_ascii(b[i]) { return false; }
        i += 1;
    }
    true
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

fn trim_spaces(s: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    var hi = s.len;
    while lo < hi && (s[lo] == ' ' || s[lo] == '\t') { lo += 1; }
    while hi > lo && (s[hi - 1] == ' ' || s[hi - 1] == '\t') { hi -= 1; }
    s[lo..hi]
}

fn push_cap(list: KeycapList&, s: const u8[:]) {
    if list.items.len >= 8 { return; }
    var b: u8[..16] = [];
    let n = min(s.len, 16);
    if n > 0 { b.append(s[0..n]); }
    list.items.push(b);
}

fn platform_tokens(plat: ShortcutPlatform, chord: const u8[:]) -> KeycapList {
    var ctrl = false;
    var alt = false;
    var shift = false;
    var cmd = false;
    var key_buf: u8[..16] = [];
    var has_key = false;

    var start: i64 = 0;
    var i: i64 = 0;
    while i <= chord.len {
        if i == chord.len || chord[i] == '+' {
            let tok = trim_spaces(chord[start..i]);
            if tok.len > 0 {
                if eq_ci(tok, "ctrl") || eq_ci(tok, "control") || tok == "⌃" {
                    ctrl = true;
                } else if eq_ci(tok, "alt") || eq_ci(tok, "option") || tok == "⌥" {
                    alt = true;
                } else if eq_ci(tok, "shift") || tok == "⇧" {
                    shift = true;
                } else if eq_ci(tok, "cmd") || eq_ci(tok, "command") || eq_ci(tok, "mod") || tok == "⌘" {
                    if plat == ShortcutPlatform.Mac { cmd = true; } else { ctrl = true; }
                } else if eq_ci(tok, "meta") || eq_ci(tok, "win") || eq_ci(tok, "super") {
                    cmd = true;
                } else {
                    has_key = true;
                    key_buf.resize(0);
                    let mac = plat == ShortcutPlatform.Mac;
                    if eq_ci(tok, "enter") || eq_ci(tok, "return") {
                        key_buf.append(if mac { "↩" } else { "Enter" });
                    } else if eq_ci(tok, "tab") {
                        key_buf.append(if mac { "⇥" } else { "Tab" });
                    } else if eq_ci(tok, "backspace") {
                        key_buf.append(if mac { "⌫" } else { "Backspace" });
                    } else if eq_ci(tok, "delete") {
                        key_buf.append(if mac { "⌦" } else { "Del" });
                    } else if eq_ci(tok, "space") || tok == " " {
                        key_buf.append("Space");
                    } else if eq_ci(tok, "escape") {
                        key_buf.append("Esc");
                    } else if eq_ci(tok, "up") {
                        key_buf.append("↑");
                    } else if eq_ci(tok, "down") {
                        key_buf.append("↓");
                    } else if eq_ci(tok, "left") {
                        key_buf.append("←");
                    } else if eq_ci(tok, "right") {
                        key_buf.append("→");
                    } else if eq_ci(tok, "period") {
                        key_buf.append(".");
                    } else if eq_ci(tok, "comma") {
                        key_buf.append(",");
                    } else {
                        let klen = min(tok.len, 16);
                        var k: i64 = 0;
                        while k < klen {
                            key_buf.push(upper_ascii(tok[k]));
                            k += 1;
                        }
                    }
                }
            }
            start = i + 1;
        }
        i += 1;
    }

    var out = KeycapList {};
    let mac = plat == ShortcutPlatform.Mac;
    if ctrl { push_cap(out, if mac { "⌃" } else { "Ctrl" }); }
    if alt { push_cap(out, if mac { "⌥" } else { "Alt" }); }
    if shift { push_cap(out, if mac { "⇧" } else { "Shift" }); }
    if cmd { push_cap(out, if mac { "⌘" } else { "Win" }); }
    if has_key { push_cap(out, key_buf); }
    out
}

fn held_modifier_tokens(plat: ShortcutPlatform, ctrl: bool, alt: bool, shift: bool, meta: bool) -> KeycapList {
    var out = KeycapList {};
    let mac = plat == ShortcutPlatform.Mac;
    if ctrl { push_cap(out, if mac { "⌃" } else { "Ctrl" }); }
    if alt { push_cap(out, if mac { "⌥" } else { "Alt" }); }
    if shift { push_cap(out, if mac { "⇧" } else { "Shift" }); }
    if meta { push_cap(out, if mac { "⌘" } else { "Win" }); }
    out
}

fn contains_modifiers(plat: ShortcutPlatform, chord: const u8[:], ctrl: bool, alt: bool, shift: bool, meta: bool) -> bool {
    if chord.len == 0 { return false; }
    let toks = platform_tokens(plat, chord);
    let mac = plat == ShortcutPlatform.Mac;
    if ctrl {
        let want: const u8[:] = if mac { "⌃" } else { "Ctrl" };
        var found = false;
        var i: i64 = 0;
        while i < toks.items.len { if toks.items[i] == want { found = true; break; } i += 1; }
        if !found { return false; }
    }
    if alt {
        let want: const u8[:] = if mac { "⌥" } else { "Alt" };
        var found = false;
        var i: i64 = 0;
        while i < toks.items.len { if toks.items[i] == want { found = true; break; } i += 1; }
        if !found { return false; }
    }
    if shift {
        let want: const u8[:] = if mac { "⇧" } else { "Shift" };
        var found = false;
        var i: i64 = 0;
        while i < toks.items.len { if toks.items[i] == want { found = true; break; } i += 1; }
        if !found { return false; }
    }
    if meta {
        let want: const u8[:] = if mac { "⌘" } else { "Win" };
        var found = false;
        var i: i64 = 0;
        while i < toks.items.len { if toks.items[i] == want { found = true; break; } i += 1; }
        if !found { return false; }
    }
    true
}

fn platform_matches(plat: ShortcutPlatform, a: const u8[:], b: const u8[:]) -> bool {
    if a.len == 0 || b.len == 0 { return false; }
    let ta = platform_tokens(plat, a);
    let tb = platform_tokens(plat, b);
    if ta.items.len != tb.items.len { return false; }
    var i: i64 = 0;
    while i < ta.items.len {
        if ta.items[i] != tb.items[i] { return false; }
        i += 1;
    }
    true
}

fn platform_spoken(plat: ShortcutPlatform, chord: const u8[:]) -> u8[..96] {
    let toks = platform_tokens(plat, chord);
    var out: u8[..96] = [];
    var i: i64 = 0;
    while i < toks.items.len {
        if i > 0 && out.len < 96 { out.push(' '); }
        let k = toks.items[i];
        let word = if k == "⌘" { "Command" }
            else if k == "⌃" || k == "Ctrl" { "Control" }
            else if k == "⌥" { "Option" }
            else if k == "⇧" { "Shift" }
            else if k == "⇥" { "Tab" }
            else if k == "↩" { "Return" }
            else if k == "⌫" { "Backspace" }
            else if k == "⌦" { "Delete" }
            else if k == "." { "Period" }
            else if k == "," { "Comma" }
            else { k };
        let room = min(96 - out.len, word.len);
        if room > 0 { out.append(word[0..room]); }
        i += 1;
    }
    out
}

fn chord_from_event(plat: ShortcutPlatform, ev: kui_ui::UiEvent, key_name: const u8[:]) -> u8[..48] {
    var out: u8[..48] = [];
    if ev.ctrl {
        out.append(if plat == ShortcutPlatform.Windows { "Mod" } else { "Ctrl" });
    }
    if ev.meta {
        if out.len > 0 { out.push('+'); }
        out.append(if plat == ShortcutPlatform.Mac { "Cmd" } else { "Win" });
    }
    if ev.alt {
        if out.len > 0 { out.push('+'); }
        out.append("Alt");
    }
    if ev.shift {
        if out.len > 0 { out.push('+'); }
        out.append("Shift");
    }
    if key_name.len > 0 {
        if out.len > 0 { out.push('+'); }
        let normalized = if key_name == " " { "Space" } else { key_name };
        let n = min(normalized.len, 48 - out.len);
        var i: i64 = 0;
        while i < n {
            out.push(upper_ascii(normalized[i]));
            i += 1;
        }
    }
    out
}

fn matches_keystroke(plat: ShortcutPlatform, chord: const u8[:], ev: kui_ui::UiEvent, key_name: const u8[:]) -> bool {
    if chord.len == 0 || is_modifier_key(key_name) { return false; }
    let struck = chord_from_event(plat, ev, key_name);
    platform_matches(plat, chord, struck)
}

fn is_modifier_key(k: const u8[:]) -> bool {
    eq_ci(k, "control") || eq_ci(k, "ctrl") || eq_ci(k, "shift") || eq_ci(k, "alt") || eq_ci(k, "option")
        || eq_ci(k, "meta") || eq_ci(k, "cmd") || eq_ci(k, "command") || eq_ci(k, "super")
        || eq_ci(k, "capslock") || eq_ci(k, "fn") || eq_ci(k, "dead") || eq_ci(k, "process")
}

fn is_function_key(k: const u8[:]) -> bool {
    if k.len < 2 || k.len > 3 { return false; }
    if k[0] != 'f' && k[0] != 'F' { return false; }
    var n: i64 = 0;
    var i: i64 = 1;
    while i < k.len {
        if k[i] < '0' || k[i] > '9' { return false; }
        n = n * 10 + (k[i] - '0');
        i += 1;
    }
    n >= 1 && n <= 24
}

fn is_reserved_chord(plat: ShortcutPlatform, key: const u8[:]) -> bool {
    let list: (const u8[:])[12] = [
        "Mod+W", "Mod+T", "Mod+N", "Mod+Q", "Mod+L", "Mod+R",
        "Mod+C", "Mod+V", "Mod+X", "Mod+Z", "Mod+A", "Mod+Shift+T",
    ];
    var i: i64 = 0;
    while i < 12 {
        if platform_matches(plat, list[i], key) { return true; }
        i += 1;
    }
    false
}

fn add_poly(pb: kui_ui::PathBuilder&, pts: const f32[:], scale: f32) {
    if pts.len < 4 { return; }
    pb.move_to(kui_ui::point(pts[0] * scale, pts[1] * scale));
    var i: i64 = 2;
    while i + 1 < pts.len {
        pb.line_to(kui_ui::point(pts[i] * scale, pts[i + 1] * scale));
        i += 2;
    }
}

fn key_symbol_el(ui: kui_ui::Ui&, key: const u8[:], ink: kgpui::Hsla) -> kui_ui::El {
    let is_sym = key == "⌘" || key == "⌥" || key == "⇧" || key == "⌃"
        || key == "↩" || key == "⇥" || key == "⌫" || key == "⌦"
        || key == "↑" || key == "↓" || key == "←" || key == "→";
    if !is_sym {
        return kui_ui::text_el(ui, key)
            .text_size(12.0)
            .font_medium()
            .text_color(ink)
            .whitespace_nowrap();
    }
    let side: f32 = 11.0;
    let sc: f32 = side / 13.0;
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    if key == "⌘" {
        let sq: f32[10] = [4.0, 4.0, 9.0, 4.0, 9.0, 9.0, 4.0, 9.0, 4.0, 4.0];
        add_poly(pb, sq, sc);
        let cx: f32[4] = [4.0, 9.0, 9.0, 4.0];
        let cy: f32[4] = [4.0, 4.0, 9.0, 9.0];
        let sx: f32[4] = [-1.0, 1.0, 1.0, -1.0];
        let sy: f32[4] = [-1.0, -1.0, 1.0, 1.0];
        var j: i64 = 0;
        while j < 4 {
            let x = cx[j];
            let y = cy[j];
            let dx = sx[j];
            let dy = sy[j];
            pb.move_to(kui_ui::point(x * sc, y * sc));
            pb.line_to(kui_ui::point((x + 1.5 * dx) * sc, y * sc));
            pb.quad_to(kui_ui::point((x + 3.0 * dx) * sc, y * sc), kui_ui::point((x + 3.0 * dx) * sc, (y + 1.5 * dy) * sc));
            pb.quad_to(kui_ui::point((x + 3.0 * dx) * sc, (y + 3.0 * dy) * sc), kui_ui::point((x + 1.5 * dx) * sc, (y + 3.0 * dy) * sc));
            pb.quad_to(kui_ui::point(x * sc, (y + 3.0 * dy) * sc), kui_ui::point(x * sc, (y + 1.5 * dy) * sc));
            pb.line_to(kui_ui::point(x * sc, y * sc));
            j += 1;
        }
    } else if key == "⌥" {
        let p1: f32[8] = [0.5, 3.0, 4.0, 3.0, 9.0, 10.0, 12.5, 10.0];
        let p2: f32[4] = [8.0, 3.0, 12.5, 3.0];
        add_poly(pb, p1, sc);
        add_poly(pb, p2, sc);
    } else if key == "⇧" {
        let p1: f32[16] = [1.0, 6.0, 6.5, 1.0, 12.0, 6.0, 9.0, 6.0, 9.0, 11.5, 4.0, 11.5, 4.0, 6.0, 1.0, 6.0];
        add_poly(pb, p1, sc);
    } else if key == "⌃" {
        let p1: f32[6] = [1.0, 9.0, 6.5, 4.0, 12.0, 9.0];
        add_poly(pb, p1, sc);
    } else if key == "↩" {
        let p1: f32[6] = [12.0, 2.0, 12.0, 8.0, 1.0, 8.0];
        let p2: f32[6] = [4.5, 4.5, 1.0, 8.0, 4.5, 11.5];
        add_poly(pb, p1, sc);
        add_poly(pb, p2, sc);
    } else if key == "⇥" || key == "→" {
        let p1: f32[4] = [0.5, 6.5, 10.0, 6.5];
        let p2: f32[6] = [6.0, 2.5, 10.0, 6.5, 6.0, 10.5];
        add_poly(pb, p1, sc);
        add_poly(pb, p2, sc);
        if key == "⇥" {
            let p3: f32[4] = [12.0, 2.0, 12.0, 11.0];
            add_poly(pb, p3, sc);
        }
    } else if key == "←" {
        let p1: f32[4] = [12.0, 6.5, 1.0, 6.5];
        let p2: f32[6] = [5.0, 2.5, 1.0, 6.5, 5.0, 10.5];
        add_poly(pb, p1, sc);
        add_poly(pb, p2, sc);
    } else if key == "↑" {
        let p1: f32[4] = [6.5, 12.0, 6.5, 1.0];
        let p2: f32[6] = [2.5, 5.0, 6.5, 1.0, 10.5, 5.0];
        add_poly(pb, p1, sc);
        add_poly(pb, p2, sc);
    } else if key == "↓" {
        let p1: f32[4] = [6.5, 1.0, 6.5, 12.0];
        let p2: f32[6] = [2.5, 8.0, 6.5, 12.0, 10.5, 8.0];
        add_poly(pb, p1, sc);
        add_poly(pb, p2, sc);
    } else {
        let del = key == "⌦";
        let f0 = if del { 12.5 } else { 0.5 };
        let f1 = if del { 8.5 } else { 4.5 };
        let f2 = if del { 1.0 } else { 12.0 };
        let p1: f32[12] = [f0, 6.5, f1, 2.0, f2, 2.0, f2, 11.0, f1, 11.0, f0, 6.5];
        let x1 = if del { 7.0 } else { 6.0 };
        let x2 = if del { 4.0 } else { 9.0 };
        let p2: f32[4] = [x1, 5.0, x2, 8.0];
        let p3: f32[4] = [x2, 5.0, x1, 8.0];
        add_poly(pb, p1, sc);
        add_poly(pb, p2, sc);
        add_poly(pb, p3, sc);
    }
    pb.stroke_into(dl, 1.15, ink, true);
    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

// Surface-radius (8px) keycap with 2px bottom bevel (1px when pressed) and 1px pressed drop.
fn cap_el(ui: kui_ui::Ui&, key: const u8[:], small: bool, pressed: bool, warn: bool, p: kui::Paint) -> kui_ui::El {
    let side: f32 = if small { 22.0 } else { 26.0 };
    let warning = kui::theme_global().tokens.colors.warning;
    let bdr = if warn {
        p.faint.blend(warning.opacity(0.55))
    } else if pressed {
        p.secondary
    } else {
        p.faint.opacity(0.65)
    };
    let bg_c = if warn {
        p.panel.blend(warning.opacity(0.12))
    } else if pressed {
        p.hover
    } else {
        p.panel.blend(p.ink.opacity(0.025))
    };
    let cap = kui_ui::div(ui)
        .relative()
        .top(if pressed { 1.0 } else { 0.0 })
        .flex_none()
        .min_w(side)
        .h(side)
        .px_pad(if small { 6.0 } else { 8.0 })
        .pb(1.0)
        .rounded(kui::surface_radius())
        .border_1()
        .border_color(bdr)
        .bg(bg_c)
        .flex_row()
        .items_center()
        .justify_center()
        .child(key_symbol_el(ui, key, p.ink));
    ui.nodes[cap.idx].style.border_widths.bottom = if pressed { 1.0 } else { 2.0 };
    cap
}

fn keycaps_list_row(
    ui: kui_ui::Ui&,
    toks: const KeycapList&,
    small: bool,
    pressed: bool,
    warn: bool,
    p: kui::Paint,
    stagger_age: f32 = 10.0,
    rm: bool = true,
) -> kui_ui::El {
    var row = kui_ui::div(ui).flex_none().flex_row().items_center().gap(4.0);
    var i: i64 = 0;
    while i < toks.items.len {
        var cap = cap_el(ui, toks.items[i], small, pressed, warn, p);
        if !rm && stagger_age >= 0.0 && stagger_age < 0.60 {
            let delay = (i as f32) * 0.035;
            let t = kui_ui::ease((stagger_age - delay) / 0.26);
            cap = cap.opacity(t).top((if pressed { 1.0 } else { 0.0 }) + 4.0 * (1.0 - t));
        }
        row = row.child(cap);
        i += 1;
    }
    row
}

fn keycaps_row(ui: kui_ui::Ui&, plat: ShortcutPlatform, chord: const u8[:], small: bool, pressed: bool, warn: bool, p: kui::Paint) -> kui_ui::El {
    let toks = platform_tokens(plat, chord);
    keycaps_list_row(ui, toks, small, pressed, warn, p, 10.0, true)
}

fn set_buf(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 48);
    if n > 0 { dst.append(s[0..n]); }
}

fn set_msg(dst: u8[..96]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 96);
    if n > 0 { dst.append(s[0..n]); }
}

fn set_buf64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 64);
    if n > 0 { dst.append(s[0..n]); }
}

// Standalone ShortcutRecorder constructors & public methods
fn new(id_str: const u8[:], label: const u8[:], initial: const u8[:] = "") -> ShortcutRecorder {
    let base = kui_ui::eid_hash(id_str);
    var rec = ShortcutRecorder {
        has_value: initial.len > 0,
        has_initial: initial.len > 0,
        platform: platform_detected(),
        status_reveal: kui::form_reveal_new(false, kui_ui::eid_child(base, "status")),
        ..
    };
    set_buf(rec.id_str, id_str);
    set_buf64(rec.label_en, label);
    set_buf64(rec.label_zh, label);
    if initial.len > 0 {
        set_buf(rec.value, initial);
        set_buf(rec.initial, initial);
    }
    rec
}

fn with_conflicts(rec: ShortcutRecorder, bindings: const ShortcutBinding[:]) -> ShortcutRecorder {
    var out = rec;
    out.set_bindings(bindings);
    out
}

fn set_bindings(rec: ShortcutRecorder&, bindings: const ShortcutBinding[:]) {
    rec.bindings.resize(0);
    let n = min(bindings.len, 64);
    var i: i64 = 0;
    while i < n {
        var sb = StoredBinding {};
        set_buf64(sb.name, bindings[i].name);
        set_buf(sb.chord, bindings[i].chord);
        rec.bindings.push(sb);
        i += 1;
    }
}

fn set_platform(rec: ShortcutRecorder&, plat: ShortcutPlatform) {
    if rec.platform != plat {
        rec.platform = plat;
        rec.recorder_cancel();
    }
}

fn set_value(rec: ShortcutRecorder&, chord: const u8[:]) {
    rec.has_value = chord.len > 0;
    if chord.len > 0 { set_buf(rec.value, chord); } else { rec.value.resize(0); }
    rec.recorder_cancel();
}

fn value(rec: const ShortcutRecorder&) -> const u8[:], bool {
    if !rec.has_value { return "", false; }
    return rec.value, true;
}

fn is_recording(rec: const ShortcutRecorder&) -> bool {
    rec.recording
}

fn recorder_clear_held(rec: ShortcutRecorder&) {
    rec.held_ctrl = false;
    rec.held_alt = false;
    rec.held_shift = false;
    rec.held_meta = false;
}

fn recorder_cancel(rec: ShortcutRecorder&) {
    rec.recording = false;
    rec.has_candidate = false;
    rec.candidate.resize(0);
    rec.message_buf.resize(0);
    rec.recorder_clear_held();
}

fn recorder_commit(rec: ShortcutRecorder&, has_v: bool, chord: const u8[:], now: f64) -> bool {
    let changed = (rec.has_value != has_v) || (has_v && rec.value != chord);
    if rec.has_value && rec.value.len > 0 {
        rec.prev_caps = platform_tokens(rec.platform, rec.value);
        rec.has_prev_caps = true;
    } else {
        rec.has_prev_caps = false;
    }
    rec.has_value = has_v;
    if has_v { set_buf(rec.value, chord); } else { rec.value.resize(0); }
    rec.recorder_cancel();
    rec.caps_started_at = now;
    changed
}

fn recorder_propose_standalone(rec: ShortcutRecorder&, chord: const u8[:], ui: const kui_ui::Ui&, now: f64) -> bool {
    if rec.has_value && platform_matches(rec.platform, rec.value, chord) {
        rec.recorder_cancel();
        return false;
    }
    var conflict_idx: i64 = -1;
    var i: i64 = 0;
    while i < rec.bindings.len {
        let b = rec.bindings[i];
        if b.chord.len > 0 && platform_matches(rec.platform, b.chord, chord) {
            conflict_idx = i;
            break;
        }
        i += 1;
    }
    let reserved = is_reserved_chord(rec.platform, chord);
    if conflict_idx >= 0 || reserved {
        if conflict_idx >= 0 {
            set_msg(rec.message_buf, str(kui::tr(ui, "Already used by", "已被占用 ·"), " ", rec.bindings[conflict_idx].name));
        } else {
            set_msg(rec.message_buf, kui::tr(ui, "Reserved by the system", "系统保留的快捷键"));
        }
        rec.recording = false;
        rec.recorder_clear_held();
        rec.has_candidate = true;
        set_buf(rec.candidate, chord);
        return false;
    }
    rec.recorder_commit(true, chord, now)
}

fn update_held_from_events(
    ui: const kui_ui::Ui&,
    ctrl: bool&,
    alt: bool&,
    shift: bool&,
    meta: bool&,
) {
    var i: i64 = 0;
    while i < ui.events.len {
        let ev = ui.events[i];
        let k = ui.event_key_name(ev);
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            if ev.ctrl || eq_ci(k, "control") || eq_ci(k, "ctrl") { ctrl = true; }
            if ev.alt || eq_ci(k, "alt") || eq_ci(k, "option") { alt = true; }
            if ev.shift || eq_ci(k, "shift") { shift = true; }
            if ev.meta || eq_ci(k, "meta") || eq_ci(k, "cmd") || eq_ci(k, "command") || eq_ci(k, "super") { meta = true; }
        } else if ev.kind == kui_ui::UiEventKind.KeyUp {
            if eq_ci(k, "control") || eq_ci(k, "ctrl") { ctrl = false; }
            if eq_ci(k, "alt") || eq_ci(k, "option") { alt = false; }
            if eq_ci(k, "shift") { shift = false; }
            if eq_ci(k, "meta") || eq_ci(k, "cmd") || eq_ci(k, "command") || eq_ci(k, "super") { meta = false; }
        }
        i += 1;
    }
}

fn render(rec: ShortcutRecorder&, ui: kui_ui::Ui&) -> kui_ui::El, ShortcutChanged {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let warning = kui::theme_global().tokens.colors.warning;
    let base = kui_ui::eid_hash(rec.id_str);
    let rec_id = kui_ui::eid_child(base, "record");
    let reset_id = kui_ui::eid_child(base, "reset");
    let clear_id = kui_ui::eid_child(base, "clear");
    let replace_id = kui_ui::eid_child(base, "replace");
    let cancel_id = kui_ui::eid_child(base, "cancel");
    if rec.status_reveal.panel_id == 0 {
        rec.status_reveal = kui::form_reveal_new(false, kui_ui::eid_child(base, "status"));
    }

    var committed = false;

    // 1. Auto-cancel recording if focus blurred away (including via Tab!)
    if rec.recording && !ui.is_focused(rec_id) {
        rec.recorder_cancel();
    }

    // 2. Real keystroke capture while recording (runs cleanly with Mod+Return / Mod+Space!)
    var captured_this_frame = false;
    if rec.recording && ui.is_focused(rec_id) {
        update_held_from_events(ui, rec.held_ctrl, rec.held_alt, rec.held_shift, rec.held_meta);
        var ei: i64 = 0;
        while ei < ui.events.len {
            let ev = ui.events[ei];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let k = ui.event_key_name(ev);
                let any_mod = ev.ctrl || ev.alt || ev.meta;
                if eq_ci(k, "Tab") && !any_mod {
                    rec.recorder_cancel();
                    captured_this_frame = true;
                    break;
                } else if eq_ci(k, "Escape") && !any_mod && !ev.shift {
                    rec.recorder_cancel();
                    captured_this_frame = true;
                    break;
                } else if (eq_ci(k, "Backspace") || eq_ci(k, "Delete")) && !any_mod && !ev.shift {
                    if rec.recorder_commit(false, "", now) { committed = true; }
                    captured_this_frame = true;
                    break;
                } else if is_modifier_key(k) {
                    // Live modifier preview stays visible while held
                } else if !any_mod && !is_function_key(k) {
                    set_msg(rec.message_buf, kui::tr(ui, "Include Command, Control, or Alt", "请同时按住修饰键"));
                    captured_this_frame = true;
                    break;
                } else {
                    let chord = chord_from_event(rec.platform, ev, k);
                    if rec.recorder_propose_standalone(chord, ui, now) {
                        committed = true;
                    }
                    captured_this_frame = true;
                    break;
                }
            }
            ei += 1;
        }
    } else if !rec.recording && ui.is_focused(rec_id) {
        // Non-recording focused keyboard shortcuts: Backspace/Delete clears; Escape cancels conflict candidate
        var ei: i64 = 0;
        while ei < ui.events.len {
            let ev = ui.events[ei];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let k = ui.event_key_name(ev);
                let any_mod = ev.ctrl || ev.alt || ev.meta || ev.shift;
                if !any_mod && (eq_ci(k, "Backspace") || eq_ci(k, "Delete")) {
                    if rec.has_value || rec.has_candidate {
                        if rec.recorder_commit(false, "", now) { committed = true; }
                    }
                    break;
                } else if !any_mod && eq_ci(k, "Escape") && rec.has_candidate {
                    rec.recorder_cancel();
                    break;
                }
            }
            ei += 1;
        }
    }

    // 3. Button clicks (focus returns to rec_id after action buttons!)
    if !captured_this_frame && ui.was_clicked(rec_id) {
        if rec.recording {
            rec.recorder_cancel();
        } else {
            rec.recorder_cancel();
            rec.recording = true;
            rec.listen_started_at = now;
            ui.set_focus(rec_id, true);
        }
    }
    if ui.was_clicked(reset_id) {
        if rec.has_initial {
            var init_copy: u8[..48] = [];
            init_copy.append(rec.initial);
            if rec.recorder_propose_standalone(init_copy, ui, now) { committed = true; }
        } else {
            if rec.recorder_commit(false, "", now) { committed = true; }
        }
        ui.set_focus(rec_id, ui.click_from_keyboard);
    }
    if ui.was_clicked(clear_id) {
        if rec.recorder_commit(false, "", now) { committed = true; }
        ui.set_focus(rec_id, ui.click_from_keyboard);
    }
    if ui.was_clicked(replace_id) && rec.has_candidate {
        var cand: u8[..48] = [];
        cand.append(rec.candidate);
        if rec.recorder_commit(true, cand, now) { committed = true; }
        ui.set_focus(rec_id, ui.click_from_keyboard);
    }
    if ui.was_clicked(cancel_id) {
        rec.recorder_cancel();
        ui.set_focus(rec_id, ui.click_from_keyboard);
    }

    let pending = rec.has_candidate;
    let sel_empty = if pending { rec.candidate.len == 0 } else if rec.has_value { rec.value.len == 0 } else { true };
    let name = kui::tr(ui, rec.label_en, rec.label_zh);

    var keys = kui_ui::div(ui).relative().flex_row().items_center().gap(4.0);
    if rec.recording {
        let alpha: f32 = if rm {
            1.0
        } else {
            ui.request_animation_frame();
            let age = (now - rec.listen_started_at) as f32;
            0.675 + 0.325 * cos(age * TAU / 1.4)
        };
        keys = keys.child(
            kui_ui::div(ui)
                .size(7.0)
                .ml(3.0)
                .mr(2.0)
                .rounded_full()
                .bg(p.ink.opacity(alpha))
        );
    }

    let held_any = rec.held_ctrl || rec.held_alt || rec.held_shift || rec.held_meta;
    if rec.recording {
        if held_any {
            let held_toks = held_modifier_tokens(rec.platform, rec.held_ctrl, rec.held_alt, rec.held_shift, rec.held_meta);
            keys = keys.child(keycaps_list_row(ui, held_toks, false, true, false, p, 10.0, rm));
        } else {
            keys = keys.child(
                kui_ui::text_el(ui, kui::tr(ui, "Press keys", "按下快捷键"))
                    .text_size(12.5)
                    .text_color(p.faint)
                    .whitespace_nowrap()
            );
        }
    } else if sel_empty {
        keys = keys.child(
            kui_ui::text_el(ui, kui::tr(ui, "Record shortcut", "录制快捷键"))
                .text_size(12.5)
                .text_color(p.faint)
                .whitespace_nowrap()
        );
    } else {
        let caps_age: f32 = if rm { 10.0 } else { (now - rec.caps_started_at) as f32 };
        let pressed_cap = !rm && !pending && caps_age >= 0.0 && caps_age < 0.35;
        let stagger_active = !rm && !pending && caps_age >= 0.0 && caps_age < 0.50;
        if pressed_cap || stagger_active { ui.request_animation_frame(); }

        // Outgoing 0.10s fade of previous keycaps on commit
        if !rm && !pending && rec.has_prev_caps && caps_age >= 0.0 && caps_age < 0.10 {
            let out_a = 1.0 - kui_ui::standard_ease(caps_age / 0.10);
            keys = keys.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(0.0)
                    .opacity(out_a)
                    .child(keycaps_list_row(ui, rec.prev_caps, false, false, false, p, 10.0, true))
            );
        }
        if pending {
            keys = keys.child(keycaps_row(ui, rec.platform, rec.candidate, false, false, true, p));
        } else {
            let cur_toks = platform_tokens(rec.platform, rec.value);
            keys = keys.child(keycaps_list_row(ui, cur_toks, false, pressed_cap, false, p, caps_age, rm));
        }
    }

    let rec_aria = if rec.recording {
        str(name, " · ", kui::tr(ui, "Recording", "正在录制"))
    } else if sel_empty {
        str(name, " · ", kui::tr(ui, "Unassigned", "未设置"))
    } else if pending {
        str(name, " · ", platform_spoken(rec.platform, rec.candidate))
    } else {
        str(name, " · ", platform_spoken(rec.platform, rec.value))
    };

    let rec_area = kui_ui::div(ui)
        .id_u64(rec_id)
        .role(kgpui::Role.Button)
        .aria_label(rec_aria)
        .aria_toggled(if rec.recording { kgpui::Toggled.True } else { kgpui::Toggled.False })
        .tab_index(0)
        .flex_1()
        .min_w_0()
        .h_full()
        .pl(9.0)
        .pr(6.0)
        .rounded(r)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .child(keys);

    let bdr_col = if pending { warning }
        else if rec.recording || ui.is_focus_visible(rec_id) || ui.is_hovered(rec_id) { p.ink }
        else { p.faint.opacity(0.68) };
    let ctl_bg = if rec.recording { p.panel.blend(p.hover.opacity(0.30)) } else { p.panel };

    var control = kui_ui::div(ui)
        .w_full()
        .h(44.0)
        .gap(2.0)
        .pr(4.0)
        .rounded(r)
        .border_1()
        .border_color(bdr_col)
        .bg(ctl_bg)
        .flex_row()
        .items_center()
        .child(rec_area);

    let at_default = (rec.has_value == rec.has_initial)
        && (!rec.has_value || platform_matches(rec.platform, rec.value, rec.initial));
    if (!at_default || pending) && !rec.recording {
        control = control.child(
            kui::form_glyph(ui, reset_id, kui::tr(ui, "Reset shortcut", "恢复默认快捷键"), kui::Glyph.Undo)
        );
    }
    if rec.has_value && !rec.recording && !pending {
        control = control.child(
            kui::form_glyph(ui, clear_id, kui::tr(ui, "Clear shortcut", "清除快捷键"), kui::Glyph.Close)
        );
    }

    var root = kui::form_col(ui, 8.0)
        .id_u64(base)
        .w_full()
        .child(
            kui_ui::text_el(ui, name)
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink)
        )
        .child(control);

    // Animated FormReveal status row (0.24s enter / 0.16s exit, 8px lift, Role.Status)
    let show_status = rec.message_buf.len > 0 || rec.recording;
    let status_t = rec.status_reveal.sample(ui, show_status, 0.24, 0.16);
    if show_status || status_t > 0.0 {
        var msg_left = kui_ui::div(ui).flex_row().items_center().gap(6.0).flex_1().min_w_0();
        if pending {
            msg_left = msg_left.child(kui_ui::div(ui).flex_none().size(6.0).rounded_full().bg(warning));
        }
        let status_txt = if rec.message_buf.len > 0 {
            rec.message_buf
        } else {
            kui::tr(ui, "Esc to cancel, Backspace to clear", "Esc 取消，退格键清除")
        };
        msg_left = msg_left.child(
            kui_ui::text_el(ui, status_txt)
                .text_size(12.0)
                .text_color(p.faint)
        );
        var msg_row = kui_ui::div(ui)
            .role(kgpui::Role.Status)
            .w_full()
            .flex_row()
            .flex_wrap()
            .items_center()
            .justify_between()
            .gap(6.0)
            .child(msg_left);
        if pending {
            msg_row = msg_row.child(
                kui_ui::div(ui)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .child(
                        kui_ui::div(ui)
                            .id_u64(replace_id)
                            .role(kgpui::Role.Button)
                            .aria_label(kui::tr(ui, "Use anyway", "仍然使用"))
                            .tab_index(0)
                            .h(22.0)
                            .px_pad(4.0)
                            .border_b_1()
                            .border_color(p.ink)
                            .cursor_pointer()
                            .focus_ring(p.focus)
                            .flex_row()
                            .items_center()
                            .child(kui_ui::text_el(ui, kui::tr(ui, "Use anyway", "仍然使用")).text_size(12.0).font_medium().text_color(p.ink).whitespace_nowrap())
                    )
                    .child(
                        kui_ui::div(ui)
                            .id_u64(cancel_id)
                            .role(kgpui::Role.Button)
                            .aria_label(kui::tr(ui, "Cancel", "取消"))
                            .tab_index(0)
                            .h(22.0)
                            .px_pad(4.0)
                            .cursor_pointer()
                            .focus_ring(p.focus)
                            .flex_row()
                            .items_center()
                            .child(kui_ui::text_el(ui, kui::tr(ui, "Cancel", "取消")).text_size(12.0).text_color(p.faint).whitespace_nowrap())
                    )
            );
        }
        root = root.child(kui::form_reveal_wrap(rec.status_reveal, ui, msg_row, status_t, show_status, 24.0, 8.0));
    }

    var ev_out = ShortcutChanged { has_value: rec.has_value, changed: committed, .. };
    if rec.has_value { set_buf(ev_out.chord, rec.value); }
    return root, ev_out;
}

fn shortcut_name_en(i: i64) -> const u8[:] {
    match i {
        0 => "Open command menu",
        1 => "Create issue",
        2 => "Toggle sidebar",
        3 => "Go to inbox",
        4 => "Go to projects",
        5 => "Search everything",
        6 => "Bold",
        7 => "Insert link",
        _ => "Save draft",
    }
}

fn shortcut_name_zh(i: i64) -> const u8[:] {
    match i {
        0 => "打开命令菜单",
        1 => "创建问题",
        2 => "切换侧栏",
        3 => "前往收件箱",
        4 => "前往项目",
        5 => "全局搜索",
        6 => "粗体",
        7 => "插入链接",
        _ => "保存草稿",
    }
}

fn shortcut_default(i: i64) -> const u8[:] {
    match i {
        0 => "Mod+K",
        1 => "Alt+N",
        2 => "Mod+.",
        3 => "Alt+1",
        4 => "Alt+2",
        5 => "Shift+Mod+F",
        6 => "Mod+B",
        7 => "Shift+Mod+L",
        _ => "Mod+S",
    }
}

var sc_demos: ShortcutDemo[24] = [ShortcutDemo {}; 24];

fn init_demo_slot(d: ShortcutDemo&) {
    d.platform = ShortcutPlatform.Mac;
    d.plat_offset = kui_ui::slide_snappy(0.0);
    d.plat_has_offset = true;
    d.plat_active = 0;
    d.opened = false;
    d.held_ctrl = false;
    d.held_alt = false;
    d.held_shift = false;
    d.held_meta = false;
    d.matched_row = -1;
    d.matched_at = -10.0;
    d.search = kui::editor_new("sc-search", kui::InputMode.Search, "Search shortcuts");

    var i: i64 = 0;
    while i < 9 {
        set_buf(d.values[i], shortcut_default(i));
        i += 1;
    }
    i = 0;
    while i < 3 {
        let fid: const u8[:] = if i == 0 { "sc-0" } else if i == 1 { "sc-1" } else { "sc-2" };
        d.fields[i] = new(fid, shortcut_name_en(i), shortcut_default(i));
        set_buf64(d.fields[i].label_en, shortcut_name_en(i));
        set_buf64(d.fields[i].label_zh, shortcut_name_zh(i));
        d.fields[i].platform = ShortcutPlatform.Mac;
        i += 1;
    }
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let slot = max(0, min(23, ui.preview_slot));
    let d .= sc_demos[slot];

    let plat_opts: kui::FormOption[2] = [
        kui::FormOption { value: "mac", label: "Mac" },
        kui::FormOption { value: "windows", label: "Windows" },
    ];

    if ui.begin_demo("demo:shortcut_recorder:session") {
        init_demo_slot(d);
    }

    let two_col = ui.viewport_w >= 620.0;
    let inset: f32 = if ui.viewport_w < 425.0 { 16.0 } else if two_col { 20.0 } else { 24.0 };

    // Platform switcher using SegmentedControl inside 148px slot
    var plat_seg = kui_segmented_control::new("sc-platform", kui::tr(ui, "Key style", "键帽样式"));
    kui::form_choices_sync(plat_seg.choices, plat_opts);
    plat_seg.choices.slots[0].selected = d.platform == ShortcutPlatform.Mac;
    plat_seg.choices.slots[1].selected = d.platform == ShortcutPlatform.Windows;
    plat_seg.choices.offset = d.plat_offset;
    plat_seg.choices.has_offset = d.plat_has_offset;
    plat_seg.choices.active = d.plat_active;
    let seg_el, seg_ev = kui_segmented_control::render_options(plat_seg, ui, plat_opts);
    d.plat_offset = plat_seg.choices.offset;
    d.plat_has_offset = plat_seg.choices.has_offset;
    d.plat_active = plat_seg.choices.active;
    if seg_ev.changed {
        let next_plat = if seg_ev.key == "windows" { ShortcutPlatform.Windows } else { ShortcutPlatform.Mac };
        if d.platform != next_plat {
            d.platform = next_plat;
            var fi: i64 = 0;
            while fi < 3 {
                let fld .= demo_field_ref(d, fi);
                fld.set_platform(next_plat);
                fi += 1;
            }
            d.opened = false;
            d.matched_row = -1;
        }
    }

    let chooser = kui_ui::div(ui)
        .w(148.0)
        .flex_none()
        .child(seg_el);

    let header = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Shortcuts", "快捷键"))
                .text_size(18.0)
                .font_semibold()
                .text_color(p.ink)
        )
        .child(chooser);

    var form = kui_ui::div(ui)
        .p(inset)
        .gap(16.0)
        .flex_col()
        .child(header);
    if two_col { form = form.flex_1().min_w_0(); }

    var any_recording = false;
    var fi: i64 = 0;
    while fi < 3 {
        // Populate other 8 bindings as conflicts for this recorder
        var conflicts: ShortcutBinding[>..] = [];
        var bi: i64 = 0;
        while bi < 9 {
            if bi != fi && d.values[bi].len > 0 {
                conflicts.push(binding_new(kui::tr(ui, shortcut_name_en(bi), shortcut_name_zh(bi)), d.values[bi]));
            }
            bi += 1;
        }
        let fld .= demo_field_ref(d, fi);
        fld.set_bindings(conflicts);
        let field_el, ev = fld.render(ui);
        if fld.recording { any_recording = true; }
        if ev.changed {
            d.opened = false;
            var next_chord: u8[..48] = [];
            if ev.has_value { next_chord.append(ev.chord); }
            var j: i64 = 0;
            while j < 9 {
                if j != fi && next_chord.len > 0 && platform_matches(d.platform, d.values[j], next_chord) {
                    d.values[j].resize(0);
                    if j < 3 {
                        let other .= demo_field_ref(d, j);
                        other.has_value = false;
                        other.value.resize(0);
                    }
                }
                j += 1;
            }
            d.values[fi] = next_chord;
        }
        form = form.child(field_el);
        fi += 1;
    }

    // Live test-shortcut prompt: clicking focuses row (does NOT toggle opened directly!)
    let test_id = kui_ui::eid_hash("test-shortcut");
    if ui.was_clicked(test_id) {
        ui.set_focus(test_id, ui.click_from_keyboard);
    }
    if ui.is_focused(test_id) {
        var ei: i64 = 0;
        while ei < ui.events.len {
            let ev = ui.events[ei];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let k = ui.event_key_name(ev);
                if eq_ci(k, "Escape") {
                    d.opened = false;
                } else if matches_keystroke(d.platform, d.values[0], ev, k) {
                    d.opened = true;
                }
            }
            ei += 1;
        }
    }

    var test_row = kui_ui::div(ui)
        .id_u64(test_id)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "Test shortcut", "测试快捷键"))
        .tab_index(0)
        .w_full()
        .min_h(30.0)
        .px_pad(6.0)
        .py_pad(4.0)
        .rounded(r)
        .hover_bg(p.hover)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(5.0);
    if d.opened {
        test_row = test_row.child(
            kui_ui::text_el(ui, kui::tr(ui, "Command menu opened", "命令菜单已打开"))
                .text_size(12.0)
                .font_medium()
                .text_color(p.ink)
        );
    } else if d.values[0].len == 0 {
        test_row = test_row.child(
            kui_ui::text_el(ui, kui::tr(ui, "Record a shortcut to try it here", "先录制快捷键，即可在此试用"))
                .text_size(12.0)
                .text_color(p.secondary)
        );
    } else {
        test_row = test_row
            .child(kui_ui::text_el(ui, kui::tr(ui, "Press", "按")).text_size(12.0).text_color(p.secondary))
            .child(keycaps_row(ui, d.platform, d.values[0], true, false, false, p))
            .child(kui_ui::text_el(ui, kui::tr(ui, "here to open the command menu", "在这里打开命令菜单")).text_size(12.0).text_color(p.secondary));
    }
    form = form.child(test_row);

    // Live held-modifier & matched-row tracking for reference list
    if !any_recording && !ui.is_focused(d.search.id) {
        update_held_from_events(ui, d.held_ctrl, d.held_alt, d.held_shift, d.held_meta);
        var ei: i64 = 0;
        while ei < ui.events.len {
            let ev = ui.events[ei];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let k = ui.event_key_name(ev);
                if !is_modifier_key(k) {
                    var ri: i64 = 0;
                    while ri < 9 {
                        if matches_keystroke(d.platform, d.values[ri], ev, k) {
                            d.matched_row = ri;
                            d.matched_at = now;
                            break;
                        }
                        ri += 1;
                    }
                }
            }
            ei += 1;
        }
    } else {
        d.held_ctrl = false;
        d.held_alt = false;
        d.held_shift = false;
        d.held_meta = false;
    }
    let demo_held_any = d.held_ctrl || d.held_alt || d.held_shift || d.held_meta;
    let match_active = d.matched_row >= 0 && (rm || (now - d.matched_at) < 0.75);
    if !rm && d.matched_row >= 0 && (now - d.matched_at) < 0.75 {
        ui.request_animation_frame();
    }

    // Right column: searchable shortcut reference with real input_line
    d.search.placeholder = kui::tr(ui, "Search shortcuts", "搜索快捷键");
    let sev = d.search.handle_input(ui);
    if sev == kui::EditEvent.Cancelled {
        d.search.set_text("");
    }
    let clear_s_id = kui_ui::eid_hash("sc-clear-search");
    if ui.was_clicked(clear_s_id) {
        d.search.set_text("");
        ui.set_focus(d.search.id, ui.click_from_keyboard);
    }
    let q = d.search.text_value();
    let s_focused = ui.is_focused(d.search.id);

    var search_box = kui_ui::div(ui)
        .w_full()
        .h(36.0)
        .pl(12.0)
        .pr(6.0)
        .gap(8.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(if s_focused { p.faint } else { p.line })
        .flex_row()
        .items_center()
        .child(kui::glyph_icon(ui, kui::Glyph.Search, 15.0, p.faint))
        .child(
            kui::input_line(
                ui,
                d.search,
                d.search.placeholder,
                14.0,
                34.0,
                p.ink,
                p.faint,
                p.focus.opacity(0.22),
            ).aria_label(d.search.placeholder)
        );
    if q.len > 0 {
        search_box = search_box.child(
            kui_ui::div(ui)
                .id_u64(clear_s_id)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Clear search", "清空搜索"))
                .tab_index(0)
                .flex_none()
                .size(26.0)
                .rounded(r)
                .hover_bg(p.hover)
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::glyph_icon(ui, kui::Glyph.Close, 16.0, p.secondary))
        );
    }

    var list = kui_ui::div(ui)
        .border_color(p.line)
        .bg(p.panel.blend(p.stage.opacity(0.30)))
        .p(inset)
        .flex_col()
        .gap(0.0)
        .child(search_box);
    if two_col {
        list = list.flex_1().min_w_0().border_l_1();
    } else {
        list = list.w_full().border_t_1();
    }

    let group_en: (const u8[:])[3] = ["Workspace", "Navigation", "Editing"];
    let group_zh: (const u8[:])[3] = ["工作空间", "导航", "编辑"];
    var any_row = false;
    var g: i64 = 0;
    while g < 3 {
        var first_in_group = true;
        var k_i: i64 = 0;
        while k_i < 3 {
            let idx = g * 3 + k_i;
            let name_en = shortcut_name_en(idx);
            let name_zh = shortcut_name_zh(idx);
            let name = kui::tr(ui, name_en, name_zh);
            let val = d.values[idx];
            let spoken = platform_spoken(d.platform, val);
            let hit = q.len == 0
                || contains_ci(group_en[g], q)
                || contains_ci(group_zh[g], q)
                || contains_ci(name_en, q)
                || contains_ci(name_zh, q)
                || contains_ci(val, q)
                || contains_ci(spoken, q);
            if hit {
                if first_in_group {
                    list = list.child(
                        kui_ui::div(ui)
                            .mt(12.0)
                            .mb(4.0)
                            .child(kui_ui::text_el(ui, kui::tr(ui, group_en[g], group_zh[g])).text_size(12.0).text_color(p.faint))
                    );
                }
                let mods_match = !demo_held_any || contains_modifiers(d.platform, val, d.held_ctrl, d.held_alt, d.held_shift, d.held_meta);
                let is_matched_row = match_active && d.matched_row == idx;
                var row_el = kui_ui::div(ui)
                    .w_full()
                    .min_h(36.0)
                    .px_pad(4.0)
                    .gap(8.0)
                    .rounded(r)
                    .flex_row()
                    .items_center()
                    .justify_between()
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .child(kui_ui::text_el(ui, name).text_size(13.0).text_color(if is_matched_row { p.ink } else { p.secondary }).truncate())
                    );
                if !first_in_group {
                    row_el = row_el.border_t_1().border_color(p.line);
                }
                if is_matched_row {
                    row_el = row_el.bg(p.hover);
                }
                if !mods_match {
                    row_el = row_el.opacity(0.38);
                }
                if val.len == 0 {
                    row_el = row_el.child(kui_ui::text_el(ui, kui::tr(ui, "Unassigned", "未设置")).text_size(12.0).text_color(p.faint).flex_none());
                } else {
                    let row_pressed = is_matched_row || (demo_held_any && mods_match);
                    row_el = row_el.child(keycaps_row(ui, d.platform, val, true, row_pressed, false, p));
                }
                list = list.child(row_el);
                any_row = true;
                first_in_group = false;
            }
            k_i += 1;
        }
        g += 1;
    }
    if !any_row {
        list = list.child(
            kui_ui::div(ui)
                .py_pad(16.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "No matching shortcuts", "没有匹配的快捷键")).text_size(12.5).text_color(p.faint))
        );
    }

    var shell = kui_ui::div(ui)
        .id("shortcuts-demo")
        .w_full()
        .max_w(if two_col { 720.0 } else { 522.0 })
        .min_w_0()
        .border_1()
        .border_color(p.line)
        .rounded(r)
        .overflow_hidden()
        .bg(p.panel)
        .child(form)
        .child(list);
    if two_col {
        shell = shell.flex_row().items_stretch();
    } else {
        shell = shell.flex_col();
    }

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .justify_center()
        .child(shell)
}
