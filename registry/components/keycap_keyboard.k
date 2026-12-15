// KeycapKeyboard — A mechanical keyboard preview with interactive keycaps and a typed text readout.
// Source-to-source pure-K port of KUI registry/src/components/keycap_keyboard.rs
// and apps/story/src/extra_story/keycap_keyboard.rs.

namespace kui_keycap_keyboard;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.init;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;

let SRC_KEY: u8 = 1;
let SRC_POINTER: u8 = 2;
let SRC_ACTIVATE: u8 = 4;
let SRC_PULSE: u8 = 8;
let SRC_MODIFIER: u8 = 16;

let DOWN_SECS: f32 = 0.035;
let RETURN_SECS: f32 = 0.20;
let GLOW_SECS: f32 = 0.70;
let FADE_SECS: f32 = 0.14;
let IDLE_SECS: f32 = 0.60;
let BLINK_SECS: f32 = 0.55;

enum KeycapLayout {
    Compact,
    Letters,
}

enum KeycapListen {
    Focus,
    Window,
}

struct Keycap {
    key: u8[..16] = [],
    span: f32 = 1.0,
}

struct KeycapValueChanged {
    changed: bool = false,
    value: u8[>..] = [],
}

fn is_finite_f32(v: f32) -> bool {
    v == v && abs(v) < 1e30
}

fn normalize_keycap_alias(raw: const u8[:]) -> const u8[:] {
    if raw == " " { return "space"; }
    if raw == "return" || raw == "Return" { return "enter"; }
    if raw == "delete" || raw == "Delete" || raw == "Backspace" { return "backspace"; }
    if raw == "capslock" || raw == "caps lock" || raw == "CapsLock" { return "caps"; }
    if raw == "cmd" || raw == "command" || raw == "meta" || raw == "Meta" { return "platform"; }
    if raw == "ctrl" || raw == "Control" { return "control"; }
    if raw == "opt" || raw == "option" || raw == "Alt" { return "alt"; }
    if raw == "Shift" { return "shift"; }
    if raw == "Tab" { return "tab"; }
    if raw == "Space" { return "space"; }
    raw
}

fn keycap_new(key_in: const u8[:]) -> Keycap {
    let norm = normalize_keycap_alias(key_in);
    var buf: u8[..16] = [];
    let n = min(16, norm.len);
    if n > 0 { buf.append(norm[0..n]); }
    Keycap { key: buf, span: 1.0 }
}

fn keycap_with_span(cap: Keycap, span: f32) -> Keycap {
    var sp = cap.span;
    if is_finite_f32(span) {
        sp = kui_ui::clampf(span, 1.0, 24.0);
    }
    Keycap { span: sp, ..cap }
}

fn keycap_legend(key: const u8[:]) -> const u8[:] {
    if key == "backspace" { return "⌫"; }
    if key == "enter" { return "↵"; }
    if key == "shift" { return "⇧"; }
    if key == "space" { return ""; }
    if key == "control" { return "ctrl"; }
    if key == "alt" { return "opt"; }
    if key == "platform" { return "cmd"; }
    key
}

fn keycap_label(ui: const kui_ui::Ui&, key: const u8[:]) -> const u8[:] {
    if key == "backspace" { return kui::tr(ui, "Delete", "删除"); }
    if key == "enter" { return kui::tr(ui, "Return", "回车"); }
    if key == "space" { return kui::tr(ui, "Space", "空格"); }
    if key == "tab" { return kui::tr(ui, "Tab", "制表"); }
    if key == "caps" { return kui::tr(ui, "Caps lock", "大写锁定"); }
    if key == "shift" { return "Shift"; }
    if key == "control" { return "Control"; }
    if key == "alt" { return "Option"; }
    if key == "platform" { return "Command"; }
    key
}

fn is_left_aligned_key(key: const u8[:]) -> bool {
    key == "shift" || key == "enter" || key == "backspace" || key == "caps" ||
    key == "tab" || key == "control" || key == "alt" || key == "platform"
}

fn shift_key_char(key: const u8[:]) -> const u8[:] {
    if key == "`" { return "~"; }
    if key == "1" { return "!"; }
    if key == "2" { return "@"; }
    if key == "3" { return "#"; }
    if key == "4" { return "$"; }
    if key == "5" { return "%"; }
    if key == "6" { return "^"; }
    if key == "7" { return "&"; }
    if key == "8" { return "*"; }
    if key == "9" { return "("; }
    if key == "0" { return ")"; }
    if key == "-" { return "_"; }
    if key == "=" { return "+"; }
    if key == "[" { return "{"; }
    if key == "]" { return "}"; }
    if key == "\\" { return "|"; }
    if key == ";" { return ":"; }
    if key == "'" { return "\""; }
    if key == "," { return "<"; }
    if key == "." { return ">"; }
    if key == "/" { return "?"; }
    if key == "a" { return "A"; } if key == "b" { return "B"; } if key == "c" { return "C"; }
    if key == "d" { return "D"; } if key == "e" { return "E"; } if key == "f" { return "F"; }
    if key == "g" { return "G"; } if key == "h" { return "H"; } if key == "i" { return "I"; }
    if key == "j" { return "J"; } if key == "k" { return "K"; } if key == "l" { return "L"; }
    if key == "m" { return "M"; } if key == "n" { return "N"; } if key == "o" { return "O"; }
    if key == "p" { return "P"; } if key == "q" { return "Q"; } if key == "r" { return "R"; }
    if key == "s" { return "S"; } if key == "t" { return "T"; } if key == "u" { return "U"; }
    if key == "v" { return "V"; } if key == "w" { return "W"; } if key == "x" { return "X"; }
    if key == "y" { return "Y"; } if key == "z" { return "Z"; }
    key
}

fn base_key_name(key: const u8[:]) -> const u8[:] {
    if key == "~" { return "`"; }
    if key == "!" { return "1"; }
    if key == "@" { return "2"; }
    if key == "#" { return "3"; }
    if key == "$" { return "4"; }
    if key == "%" { return "5"; }
    if key == "^" { return "6"; }
    if key == "&" { return "7"; }
    if key == "*" { return "8"; }
    if key == "(" { return "9"; }
    if key == ")" { return "0"; }
    if key == "_" { return "-"; }
    if key == "+" { return "="; }
    if key == "{" { return "["; }
    if key == "}" { return "]"; }
    if key == "|" { return "\\"; }
    if key == ":" { return ";"; }
    if key == "\"" { return "'"; }
    if key == "<" { return ","; }
    if key == ">" { return "."; }
    if key == "?" { return "/"; }
    normalize_keycap_alias(key)
}

fn eq_ascii_ci(a: const u8[:], b: const u8[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        var ca = a[i];
        var cb = b[i];
        if ca >= 'A' && ca <= 'Z' { ca += 32; }
        if cb >= 'A' && cb <= 'Z' { cb += 32; }
        if ca != cb { return false; }
        i += 1;
    }
    true
}

fn utf8_encode(cp: u32, out: u8[..4]&) {
    out.resize(0);
    if cp < 0x80 {
        out.push(cp as u8);
    } else if cp < 0x800 {
        out.push((0xC0 | (cp >> 6)) as u8);
        out.push((0x80 | (cp & 0x3F)) as u8);
    } else if cp < 0x10000 {
        out.push((0xE0 | (cp >> 12)) as u8);
        out.push((0x80 | ((cp >> 6) & 0x3F)) as u8);
        out.push((0x80 | (cp & 0x3F)) as u8);
    } else if cp <= 0x10FFFF {
        out.push((0xF0 | (cp >> 18)) as u8);
        out.push((0x80 | ((cp >> 12) & 0x3F)) as u8);
        out.push((0x80 | ((cp >> 6) & 0x3F)) as u8);
        out.push((0x80 | (cp & 0x3F)) as u8);
    }
}

// Keep at most `max_graphemes` trailing Unicode extended grapheme clusters.
fn keep_tail(src: const u8[:], max_graphemes: i64) -> u8[>..] {
    var out: u8[>..] = [];
    if max_graphemes <= 0 || src.len == 0 {
        return out;
    }
    var starts: i64[>..] = [];
    var pos: i64 = 0;
    while pos < src.len {
        starts.push(pos);
        var nxt = kgpui::next_grapheme(src, pos);
        if nxt <= pos { nxt = pos + 1; }
        pos = nxt;
    }
    if starts.len <= max_graphemes {
        out.append(src);
        return out;
    }
    let cut = starts[starts.len - max_graphemes];
    out.append(src[cut..src.len]);
    out
}

struct Motion {
    held: u8 = 0,
    changed_secs: f64 = -10.0,
    start: f32 = 0.0,
    pulse_until: f64 = -1.0,
}

fn motion_elapsed(m: Motion, now: f64) -> f32 {
    if m.changed_secs < 0.0 { return GLOW_SECS + 1.0; }
    max(0.0, (now - m.changed_secs) as f32)
}

fn motion_pose(m: Motion, now: f64) -> f32 {
    let dt = motion_elapsed(m, now);
    if m.held != 0 {
        return 1.0 + (m.start - 1.0) * exp(-dt * 72.0);
    }
    if dt >= RETURN_SECS { return 0.0; }
    let t = dt / RETURN_SECS;
    let rest: f32 = if t < 0.62 {
        -0.085 * kui_ui::ease(t / 0.62)
    } else {
        -0.085 * (1.0 - kui_ui::ease((t - 0.62) / 0.38))
    };
    m.start * (1.0 - kui_ui::ease(t)) + rest
}

fn motion_glow(m: Motion, now: f64) -> f32 {
    let dt = motion_elapsed(m, now);
    if m.held != 0 {
        return kui_ui::clamp01(dt / DOWN_SECS);
    }
    pow(kui_ui::clamp01(1.0 - dt / GLOW_SECS), 2.5 as f32)
}

fn motion_change(m: Motion&, source: u8, down: bool, now: f64) {
    let old = m.held;
    if down { m.held = old | source; } else { m.held = old & (~source); }
    if (old == 0) != (m.held == 0) {
        var prev = m;
        prev.held = old;
        m.start = motion_pose(prev, now);
        m.changed_secs = now;
    }
}

fn motion_pulse(m: Motion&, now: f64) {
    motion_change(m, SRC_PULSE, true, now);
    m.pulse_until = now + 0.072;
}

fn motion_tick(m: Motion&, now: f64) -> bool {
    if m.pulse_until >= 0.0 && m.pulse_until <= now {
        let until = m.pulse_until;
        m.pulse_until = -1.0;
        motion_change(m, SRC_PULSE, false, until);
    }
    let limit: f32 = if m.held == 0 { GLOW_SECS } else { 0.09 };
    m.pulse_until >= 0.0 || motion_elapsed(m, now) < limit
}

struct Cap {
    key: Keycap = Keycap {},
    motion: Motion = Motion {},
}

struct RowSpan {
    start: i64 = 0,
    end: i64 = 0,
}

struct Metrics {
    unit: f32,
    gap_px: f32,
    travel: f32,
    pad_px: f32,
    radius: f32,
}

fn metrics_new(width: f32, span: f32) -> Metrics {
    let unit = kui_ui::clampf((width - 2.0) / (span * 1.14 - 0.14 + 0.784), 2.0, 54.0);
    Metrics {
        unit: unit,
        gap_px: unit * 0.14,
        travel: unit * 0.085,
        pad_px: unit * 0.392,
        radius: unit * 0.20,
    }
}

fn metrics_width(m: Metrics, span: f32) -> f32 {
    m.unit * span + m.gap_px * (span - 1.0)
}

struct Palette {
    shell: kgpui::Hsla,
    rim: kgpui::Hsla,
    well: kgpui::Hsla,
    top: kgpui::Hsla,
    base: kgpui::Hsla,
    edge: kgpui::Hsla,
    lip: kgpui::Hsla,
    legend: kgpui::Hsla,
    focus: kgpui::Hsla,
    accent: kgpui::Hsla,
    pressed: kgpui::Hsla,
}

fn palette_new() -> Palette {
    let p = kui::paint_get();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    if dark {
        return Palette {
            shell: kui_ui::rgb(0x0e0e0e),
            rim: kui_ui::rgb(0x1b1b1b),
            well: kui_ui::rgb(0x040404),
            top: kui_ui::rgb(0x2b2b2b),
            base: kui_ui::rgb(0x222222),
            edge: kui_ui::rgb(0x363636),
            lip: kui_ui::rgb(0x191919),
            legend: kui_ui::rgb(0xbfbfbf),
            focus: p.focus,
            accent: p.bright,
            pressed: p.inverse,
        };
    }
    Palette {
        shell: kui_ui::rgb(0xe4e4e4),
        rim: kui_ui::rgb(0xd7d7d7),
        well: kui_ui::rgb(0xd0d0d0),
        top: kui_ui::rgb(0xffffff),
        base: kui_ui::rgb(0xf2f2f2),
        edge: kui_ui::rgb(0xffffff),
        lip: kui_ui::rgb(0xd8d8d8),
        legend: kui_ui::rgb(0x4f4f4f),
        focus: p.focus,
        accent: p.bright,
        pressed: p.inverse,
    }
}

struct KeycapKeyboard {
    id_str: const u8[:] = "keycap-keyboard",
    layout: KeycapLayout = KeycapLayout.Compact,
    custom: bool = false,
    listen: KeycapListen = KeycapListen.Focus,
    rows: RowSpan[..16] = [],
    max_span: f32 = 15.0,
    value: u8[..1024] = [],
    controlled: bool = false,
    max_length: i64 = 280,
    placeholder: const u8[:] = "",
    label: const u8[:] = "",
    show_output: bool = true,
    pointer_cap: i64 = -1,
    virtual_shift: bool = false,
    last_input_secs: f64 = -10.0,
    last_added_len: i64 = 0,
    value_changed: bool = false,
    caps: Cap[>..] = [],
}

fn push_row(kb: KeycapKeyboard&, keys: const (const u8[:])[:], spans: const f32[:]) {
    let start = kb.caps.len;
    var row_span: f32 = 0.0;
    var i: i64 = 0;
    while i < keys.len {
        let sp: f32 = if i < spans.len { spans[i] } else { 1.0 };
        let kc = keycap_with_span(keycap_new(keys[i]), sp);
        row_span += kc.span;
        kb.caps.push(Cap { key: kc, motion: Motion {} });
        i += 1;
    }
    if row_span > kb.max_span { kb.max_span = row_span; }
    if kb.rows.len < 16 {
        kb.rows.push(RowSpan { start: start, end: kb.caps.len });
    }
}

fn push_keycap_row(kb: KeycapKeyboard&, caps_in: const Keycap[:]) {
    let start = kb.caps.len;
    var row_span: f32 = 0.0;
    var i: i64 = 0;
    while i < caps_in.len {
        row_span += caps_in[i].span;
        kb.caps.push(Cap { key: caps_in[i], motion: Motion {} });
        i += 1;
    }
    if row_span > kb.max_span { kb.max_span = row_span; }
    if kb.rows.len < 16 {
        kb.rows.push(RowSpan { start: start, end: kb.caps.len });
    }
}

fn rebuild_layout(kb: KeycapKeyboard&, layout: KeycapLayout) {
    kb.layout = layout;
    kb.rows.resize(0);
    kb.caps.resize(0);
    kb.virtual_shift = false;
    kb.pointer_cap = -1;
    kb.max_span = 1.0;

    if layout == KeycapLayout.Compact {
        let r0: const u8[:][14] = ["`", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=", "backspace"];
        let s0: f32[14] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 2.0];
        let r1: const u8[:][14] = ["tab", "q", "w", "e", "r", "t", "y", "u", "i", "o", "p", "[", "]", "\\"];
        let s1: f32[14] = [1.5, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.5];
        let r2: const u8[:][13] = ["caps", "a", "s", "d", "f", "g", "h", "j", "k", "l", ";", "'", "enter"];
        let s2: f32[13] = [1.75, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 2.25];
        let r3: const u8[:][12] = ["shift", "z", "x", "c", "v", "b", "n", "m", ",", ".", "/", "shift"];
        let s3: f32[12] = [2.25, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 2.75];
        let r4: const u8[:][7] = ["control", "alt", "platform", "space", "platform", "alt", "control"];
        let s4: f32[7] = [1.25, 1.25, 1.5, 7.0, 1.5, 1.25, 1.25];
        push_row(kb, r0, s0);
        push_row(kb, r1, s1);
        push_row(kb, r2, s2);
        push_row(kb, r3, s3);
        push_row(kb, r4, s4);
    } else {
        let r0: const u8[:][10] = ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"];
        let s0: f32[10] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0];
        let r1: const u8[:][9] = ["a", "s", "d", "f", "g", "h", "j", "k", "l"];
        let s1: f32[9] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0];
        let r2: const u8[:][9] = ["shift", "z", "x", "c", "v", "b", "n", "m", "backspace"];
        let s2: f32[9] = [1.5, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.5];
        let r3: const u8[:][1] = ["space"];
        let s3: f32[1] = [6.0];
        push_row(kb, r0, s0);
        push_row(kb, r1, s1);
        push_row(kb, r2, s2);
        push_row(kb, r3, s3);
    }
}

fn new(id: const u8[:] = "keycap-keyboard") -> KeycapKeyboard {
    var kb = KeycapKeyboard { id_str: id, listen: KeycapListen.Focus, .. };
    rebuild_layout(kb, KeycapLayout.Compact);
    kb
}

fn with_id(kb: KeycapKeyboard&, id: const u8[:]) { kb.id_str = id; }

fn with_layout(kb: KeycapKeyboard&, layout: KeycapLayout) {
    kb.custom = false;
    rebuild_layout(kb, layout);
}

fn set_layout(kb: KeycapKeyboard&, layout: KeycapLayout) {
    if kb.custom || kb.layout == layout { return; }
    rebuild_layout(kb, layout);
}

fn clear_rows_for_custom(kb: KeycapKeyboard&) {
    kb.custom = true;
    kb.rows.resize(0);
    kb.caps.resize(0);
    kb.virtual_shift = false;
    kb.pointer_cap = -1;
    kb.max_span = 1.0;
}

fn with_listen(kb: KeycapKeyboard&, listen: KeycapListen) { kb.listen = listen; }
fn with_placeholder(kb: KeycapKeyboard&, text: const u8[:]) { kb.placeholder = text; }
fn with_label(kb: KeycapKeyboard&, text: const u8[:]) { kb.label = text; }
fn with_show_output(kb: KeycapKeyboard&, show: bool) { kb.show_output = show; }

fn write_kb_value(dst: u8[..1024]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(1024, src.len);
    if n > 0 { dst.append(src[0..n]); }
}

fn with_max_length(kb: KeycapKeyboard&, max_len: i64) {
    kb.max_length = max(0, max_len);
    let trimmed = keep_tail(kb.value, kb.max_length);
    write_kb_value(kb.value, trimmed);
}

fn with_default_value(kb: KeycapKeyboard&, text: const u8[:]) {
    kb.controlled = false;
    let trimmed = keep_tail(text, kb.max_length);
    write_kb_value(kb.value, trimmed);
    kb.last_added_len = 0;
}

fn with_value(kb: KeycapKeyboard&, text: const u8[:]) {
    kb.controlled = true;
    let trimmed = keep_tail(text, kb.max_length);
    write_kb_value(kb.value, trimmed);
    kb.last_added_len = 0;
}

fn value(kb: const KeycapKeyboard&) -> const u8[:] {
    kb.value
}

fn set_value(kb: KeycapKeyboard&, text: const u8[:]) {
    let trimmed = keep_tail(text, kb.max_length);
    write_kb_value(kb.value, trimmed);
    kb.last_added_len = 0;
}

fn cap_index(kb: const KeycapKeyboard&, key_in: const u8[:]) -> i64 {
    let base = base_key_name(key_in);
    var i: i64 = 0;
    while i < kb.caps.len {
        if eq_ascii_ci(kb.caps[i].key.key, base) { return i; }
        i += 1;
    }
    -1
}

fn record_backspace(kb: KeycapKeyboard&, now: f64) {
    if kb.value.len > 0 {
        var prev_start: i64 = 0;
        var pos: i64 = 0;
        while pos < kb.value.len {
            prev_start = pos;
            var nxt = kgpui::next_grapheme(kb.value, pos);
            if nxt <= pos { nxt = pos + 1; }
            pos = nxt;
        }
        if !kb.controlled {
            kb.value.resize(prev_start);
        }
        kb.value_changed = true;
    }
    kb.last_input_secs = now;
    kb.last_added_len = 0;
}

fn record_insert(kb: KeycapKeyboard&, text: const u8[:], now: f64) {
    if text.len == 0 || kb.max_length <= 0 { return; }
    var combined: u8[>..] = [];
    if kb.value.len > 0 { combined.append(kb.value); }
    combined.append(text);
    let trimmed = keep_tail(combined, kb.max_length);
    if !kb.controlled {
        write_kb_value(kb.value, trimmed);
    }
    kb.value_changed = true;
    kb.last_input_secs = now;
    kb.last_added_len = min(text.len, trimmed.len);
}

fn activate_virtual_key(kb: KeycapKeyboard&, index: i64, now: f64) {
    if index < 0 || index >= kb.caps.len { return; }
    let key = kb.caps[index].key.key;
    if key == "shift" {
        kb.virtual_shift = !kb.virtual_shift;
    } else if key == "backspace" {
        record_backspace(kb, now);
    } else if key == "enter" {
        record_insert(kb, "\n", now);
    } else if key == "space" {
        record_insert(kb, " ", now);
    } else if key.len == 1 && key[0] >= 32 {
        if kb.virtual_shift {
            record_insert(kb, shift_key_char(key), now);
            kb.virtual_shift = false;
        } else {
            record_insert(kb, key, now);
        }
    }
}

fn is_focus_inside(kb: const KeycapKeyboard&, ui: const kui_ui::Ui&, base_eid: u64, out_eid: u64) -> bool, i64 {
    let f = ui.focused_eid;
    if f == 0 { return false, -1; }
    if f == base_eid || f == out_eid { return true, -1; }
    var i: i64 = 0;
    while i < kb.caps.len {
        if f == kui_ui::eid_index(base_eid, 100 + i) {
            return true, i;
        }
        i += 1;
    }
    return false, -1;
}

fn handle_events(kb: KeycapKeyboard&, ui: kui_ui::Ui&, base_eid: u64, out_eid: u64, now: f64) {
    kb.value_changed = false;
    let focused_inside, focused_cap = is_focus_inside(kb, ui, base_eid, out_eid);
    let accept_keys = focused_inside || kb.listen == KeycapListen.Window;

    // Clicking output resets caret blink brightness & focuses output.
    if ui.was_clicked(out_eid) {
        kb.last_input_secs = now;
        ui.set_focus(out_eid, false);
    }

    // Pointer hold / release on caps (matching SRC_POINTER semantics).
    var pointer_handled_cap: i64 = -1;
    var ei: i64 = 0;
    while ei < ui.events.len {
        let uev = ui.events[ei];
        if uev.kind == kui_ui::UiEventKind.MouseDown && uev.button == 1 {
            let pt = kui_ui::point(uev.x, uev.y);
            var ci: i64 = 0;
            while ci < kb.caps.len {
                let cid = kui_ui::eid_index(base_eid, 100 + ci);
                let cb = ui.bounds_of(cid);
                if cb.size.width > 0.0 && cb.contains(pt) {
                    if kb.pointer_cap >= 0 && kb.pointer_cap < kb.caps.len && kb.pointer_cap != ci {
                        motion_change(kb.caps[kb.pointer_cap].motion, SRC_POINTER, false, now);
                    }
                    kb.pointer_cap = ci;
                    motion_change(kb.caps[ci].motion, SRC_POINTER, true, now);
                    activate_virtual_key(kb, ci, now);
                    pointer_handled_cap = ci;
                    break;
                }
                ci += 1;
            }
        } else if (uev.kind == kui_ui::UiEventKind.MouseUp && uev.button == 1) || uev.cancelled {
            if kb.pointer_cap >= 0 && kb.pointer_cap < kb.caps.len {
                motion_change(kb.caps[kb.pointer_cap].motion, SRC_POINTER, false, now);
            }
            kb.pointer_cap = -1;
        }
        ei += 1;
    }
    if !ui.mouse_down_left && kb.pointer_cap >= 0 && kb.pointer_cap < kb.caps.len {
        motion_change(kb.caps[kb.pointer_cap].motion, SRC_POINTER, false, now);
        kb.pointer_cap = -1;
    }

    // Fallback click activation when a cap is clicked programmatically without prior MouseDown inside measured bounds.
    var cap_i: i64 = 0;
    while cap_i < kb.caps.len {
        let cid = kui_ui::eid_index(base_eid, 100 + cap_i);
        if ui.was_clicked_pointer(cid) && pointer_handled_cap != cap_i {
            motion_pulse(kb.caps[cap_i].motion, now);
            activate_virtual_key(kb, cap_i, now);
        }
        cap_i += 1;
    }

    // Handle physical keyboard events.
    if !accept_keys { return; }

    var space_handled = false;
    var enter_handled = false;
    var ev_idx: i64 = 0;
    while ev_idx < ui.events.len {
        let uev = ui.events[ev_idx];
        if uev.kind == kui_ui::UiEventKind.KeyDown {
            let kname = ui.event_key_name(uev);
            // Modifier hold visual feedback
            if kname == "Shift" || kname == "Control" || kname == "Alt" || kname == "Meta" || kname == "CapsLock" {
                let mi = cap_index(kb, kname);
                if mi >= 0 { motion_change(kb.caps[mi].motion, SRC_MODIFIER, true, now); }
                ev_idx += 1;
                continue;
            }
            // Shortcuts pass through unmodified
            if uev.meta || uev.ctrl || uev.alt {
                ev_idx += 1;
                continue;
            }
            let is_enter = kname == "Enter" || kname == "Return" || kname == "enter";
            let is_space = kname == "Space" || kname == " " || kname == "space";
            // Focused cap activation with Enter/Space (prevents double-input!)
            if focused_cap >= 0 && (is_enter || is_space) {
                motion_change(kb.caps[focused_cap].motion, SRC_ACTIVATE, true, now);
                activate_virtual_key(kb, focused_cap, now);
                if is_space { space_handled = true; }
                if is_enter { enter_handled = true; }
                ev_idx += 1;
                continue;
            }
            let ci = cap_index(kb, kname);
            if ci >= 0 {
                if focused_inside {
                    motion_change(kb.caps[ci].motion, SRC_KEY, true, now);
                } else {
                    motion_pulse(kb.caps[ci].motion, now);
                }
            }
            if kname == "Backspace" || kname == "backspace" || kname == "Delete" {
                record_backspace(kb, now);
            } else if is_enter {
                if !enter_handled {
                    record_insert(kb, "\n", now);
                    enter_handled = true;
                }
            } else if is_space {
                if !space_handled {
                    record_insert(kb, " ", now);
                    space_handled = true;
                }
            }
        } else if uev.kind == kui_ui::UiEventKind.KeyUp {
            let kname = ui.event_key_name(uev);
            if kname == "Shift" || kname == "Control" || kname == "Alt" || kname == "Meta" || kname == "CapsLock" {
                let mi = cap_index(kb, kname);
                if mi >= 0 { motion_change(kb.caps[mi].motion, SRC_MODIFIER, false, now); }
            } else {
                let is_enter = kname == "Enter" || kname == "Return" || kname == "enter";
                let is_space = kname == "Space" || kname == " " || kname == "space";
                if focused_cap >= 0 && (is_enter || is_space) {
                    motion_change(kb.caps[focused_cap].motion, SRC_ACTIVATE, false, now);
                }
                let ci = cap_index(kb, kname);
                if ci >= 0 {
                    motion_change(kb.caps[ci].motion, SRC_KEY, false, now);
                }
            }
        } else if uev.kind == kui_ui::UiEventKind.TextInput {
            let cp = uev.codepoint;
            if cp == 32 && space_handled {
                // Prevent double-space when browser emits both KeyDown("Space") and TextInput(" ").
                ev_idx += 1;
                continue;
            }
            if cp >= 32 && cp != 127 {
                var ch: u8[..4] = [];
                utf8_encode(cp, ch);
                if ch.len > 0 {
                    let ci = cap_index(kb, ch);
                    if ci >= 0 {
                        if focused_inside {
                            motion_pulse(kb.caps[ci].motion, now);
                        } else {
                            motion_pulse(kb.caps[ci].motion, now);
                        }
                    }
                    record_insert(kb, ch, now);
                    if cp == 32 { space_handled = true; }
                }
            }
        }
        ev_idx += 1;
    }
}

fn render_output(
    kb: const KeycapKeyboard&,
    metrics: Metrics,
    ui: kui_ui::Ui&,
    out_eid: u64,
    show_caret: bool,
    now: f64,
    reduced: bool,
) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let height = max(48.0, metrics.unit * 2.0384 + 4.0);
    let em = kui_ui::clampf(metrics.unit * 0.784, 15.0, 38.0);
    let placeholder = if kb.placeholder.len > 0 {
        kb.placeholder
    } else {
        kui::tr(ui, "Start typing", "开始输入")
    };
    let empty = kb.value.len == 0;

    let elapsed = max(0.0, (now - kb.last_input_secs) as f32);
    var caret_bright = true;
    if !empty && !reduced && elapsed > IDLE_SECS {
        let cycle = ((elapsed - IDLE_SECS) / BLINK_SECS) as i64;
        caret_bright = (cycle % 2) == 0;
    }

    var content_col = kui_ui::div(ui)
        .w_full()
        .flex_none()
        .flex_col()
        .items_center();

    if empty {
        content_col = content_col.child(
            kui_ui::text_el(ui, placeholder)
                .text_size(em)
                .line_height(em * 1.3)
                .text_color(p.faint)
                .text_center()
        );
    } else {
        let fading = !reduced && elapsed < FADE_SECS && kb.last_added_len > 0 && kb.last_added_len <= kb.value.len;
        let split_at = if fading { kb.value.len - kb.last_added_len } else { kb.value.len };
        let fade_a = if fading { kui_ui::ease(elapsed / FADE_SECS) } else { 1.0 };

        // Render line-by-line so '\n' multiline input lays out cleanly and caret follows the last line.
        var line_start: i64 = 0;
        var pos: i64 = 0;
        while true {
            while pos < kb.value.len && kb.value[pos] != '\n' { pos += 1; }
            let line_end = pos;
            let is_last_line = pos >= kb.value.len;

            var line_row = kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_center();

            if line_end > line_start {
                if fading && split_at < line_end {
                    if split_at > line_start {
                        line_row = line_row.child(
                            kui_ui::text_el(ui, kb.value[line_start..split_at])
                                .text_size(em)
                                .line_height(em * 1.3)
                                .text_color(p.ink)
                        );
                    }
                    let f_start = max(line_start, split_at);
                    line_row = line_row.child(
                        kui_ui::text_el(ui, kb.value[f_start..line_end])
                            .text_size(em)
                            .line_height(em * 1.3)
                            .text_color(p.ink.opacity(fade_a))
                    );
                } else {
                    line_row = line_row.child(
                        kui_ui::text_el(ui, kb.value[line_start..line_end])
                            .text_size(em)
                            .line_height(em * 1.3)
                            .text_color(p.ink)
                    );
                }
            } else if !is_last_line {
                // Preserve empty line height
                line_row = line_row.child(kui_ui::div(ui).w(1.0).h(em * 1.3));
            }

            if is_last_line && show_caret {
                line_row = line_row.child(
                    kui_ui::div(ui)
                        .w(2.0)
                        .h(em * 1.05)
                        .ml(1.5)
                        .rounded(1.0)
                        .flex_none()
                        .bg(if caret_bright || reduced { p.ink } else { kgpui::transparent_black() })
                );
            }
            content_col = content_col.child(line_row);

            if is_last_line { break; }
            pos += 1;
            line_start = pos;
        }
    }

    kui_ui::div(ui)
        .id_u64(out_eid)
        .role(kgpui::Role.MultilineTextInput)
        .aria_label(kui::tr(ui, "Typed text", "已输入文字"))
        .aria_value(kb.value)
        .tab_index(0)
        .w_full()
        .h(height)
        .flex_col()
        .justify_end()
        .items_center()
        .pb(2.0)
        .overflow_hidden()
        .rounded(radius)
        .border_1()
        .border_color(kgpui::transparent_black())
        .focus_ring(p.focus)
        .cursor_text()
        .child(content_col)
}

fn render_cap(
    kb: const KeycapKeyboard&,
    index: i64,
    metrics: Metrics,
    pal: Palette,
    base_eid: u64,
    ui: kui_ui::Ui&,
    now: f64,
    reduced: bool,
) -> kui_ui::El {
    let cap = kb.caps[index];
    let level = motion_glow(cap.motion, now);
    let is_shift = cap.key.key == "shift";
    let pressed = cap.motion.held != 0 || (is_shift && kb.virtual_shift);
    let pose: f32 = if reduced { 0.0 } else { motion_pose(cap.motion, now) };
    let light: f32 = if pressed { 0.86 } else { level * 0.22 };

    let top_c = pal.top.blend(pal.accent.opacity(light));
    let base_c = pal.base.blend(pal.accent.opacity(light));
    let leg_c = pal.legend.blend(pal.pressed.opacity(light));
    let w_px = metrics_width(metrics, cap.key.span);
    let unit = metrics.unit;
    let rad = min(metrics.radius, kui::surface_radius());
    let left_al = is_left_aligned_key(cap.key.key);
    let legend = keycap_legend(cap.key.key);
    let lbl = keycap_label(ui, cap.key.key);

    let lip = kui_ui::div(ui)
        .absolute()
        .left(1.0)
        .right(1.0)
        .bottom(1.0)
        .h(max(0.7, unit * 0.058))
        .rounded_bl(rad)
        .rounded_br(rad)
        .bg(pal.lip.opacity(1.0 - light * 0.55));

    var face_el = kui_ui::div(ui)
        .absolute()
        .top(metrics.travel * pose)
        .left(0.0)
        .right(0.0)
        .h(unit)
        .flex_row()
        .items_center()
        .rounded(rad)
        .bg_gradient(top_c, base_c, 1.570796)
        .border_1()
        .border_color(pal.edge.blend(pal.accent.opacity(light * 0.34)))
        .child(lip);

    if left_al {
        face_el = face_el.justify_start().pl(unit * 0.20);
    } else {
        face_el = face_el.justify_center();
    }
    if legend.len > 0 {
        face_el = face_el.child(
            kui_ui::text_el(ui, legend)
                .text_size(max(6.0, unit * 0.3074))
                .text_color(leg_c)
                .whitespace_nowrap()
        );
    }

    let well = kui_ui::div(ui)
        .absolute()
        .top(metrics.travel)
        .left(0.0)
        .right(0.0)
        .h(unit)
        .rounded(rad)
        .bg(pal.well)
        .shadow(kui_ui::box_shadow(kgpui::black().opacity(0.22), kui_ui::point(0.0, 1.0), unit * 0.17));

    var wrap = kui_ui::div(ui)
        .id_u64(kui_ui::eid_index(base_eid, 100 + index))
        .role(kgpui::Role.Button)
        .aria_label(lbl)
        .tab_index(0)
        .relative()
        .w(w_px)
        .h(unit + metrics.travel)
        .flex_none()
        .cursor_pointer()
        .rounded(rad)
        .focus_ring(pal.focus)
        .child(well);

    if is_shift {
        wrap = wrap
            .selected(kb.virtual_shift)
            .aria_toggled(if kb.virtual_shift { kgpui::Toggled.True } else { kgpui::Toggled.False });
    }

    if level > 0.006 {
        wrap = wrap.child(
            kui_ui::div(ui)
                .absolute()
                .top(metrics.travel)
                .left(0.0)
                .right(0.0)
                .h(unit)
                .rounded(rad)
                .shadow(kui_ui::box_shadow(pal.accent.opacity(level * 0.33), kui_ui::point(0.0, 0.0), unit * 0.40))
        );
    }
    wrap.child(face_el)
}

fn render(kb: KeycapKeyboard&, ui: kui_ui::Ui&) -> kui_ui::El {
    let now = kui_ui::now_secs();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let pal = palette_new();
    let radius = kui::surface_radius();
    let base_eid = kui_ui::eid_hash(kb.id_str);
    let out_eid = kui_ui::eid_child(base_eid, "output");

    handle_events(kb, ui, base_eid, out_eid, now);

    var any_motion = false;
    var ci: i64 = 0;
    while ci < kb.caps.len {
        if motion_tick(kb.caps[ci].motion, now) { any_motion = true; }
        ci += 1;
    }
    let text_fading = !reduced && kb.last_added_len > 0 && ((now - kb.last_input_secs) as f32) < FADE_SECS;
    if any_motion || text_fading {
        ui.request_animation_frame();
    }

    // Measure actual container width (min 60px, max 960px, clamped to viewport).
    let rb = ui.bounds_of(base_eid);
    let fallback_w = min(960.0, max(60.0, ui.viewport_w - 24.0));
    let measured_w = if rb.size.width > 1.0 { min(rb.size.width, max(60.0, ui.viewport_w)) } else { fallback_w };
    let vw = max(60.0, measured_w);
    let metrics = metrics_new(vw, kb.max_span);

    var board = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .gap(metrics.gap_px)
        .p(metrics.pad_px)
        .bg(pal.shell)
        .rounded(radius)
        .border_1()
        .border_color(pal.rim)
        .shadow(kui_ui::box_shadow(kgpui::black().opacity(0.08), kui_ui::point(0.0, 1.0), 2.0));

    var ri: i64 = 0;
    while ri < kb.rows.len {
        let r = kb.rows[ri];
        var row_el = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .justify_center()
            .gap(metrics.gap_px);
        var ki = r.start;
        while ki < r.end {
            row_el = row_el.child(render_cap(kb, ki, metrics, pal, base_eid, ui, now, reduced));
            ki += 1;
        }
        board = board.child(row_el);
        ri += 1;
    }

    let focused_inside, _ = is_focus_inside(kb, ui, base_eid, out_eid);
    let show_caret = (focused_inside || kb.listen == KeycapListen.Window) && kb.show_output && kb.value.len > 0;
    let aria_lbl = if kb.label.len > 0 { kb.label } else { kui::tr(ui, "Keyboard", "键盘") };

    var root = kui_ui::div(ui)
        .id_u64(base_eid)
        .role(kgpui::Role.Group)
        .aria_label(aria_lbl)
        .w_full()
        .max_w(960.0)
        .flex_col()
        .gap(20.0);

    if kb.show_output {
        root = root.child(render_output(kb, metrics, ui, out_eid, show_caret, now, reduced));
    }
    root.child(board)
}

var g_kb: KeycapKeyboard = KeycapKeyboard {};
var g_kb_session: i64 = -1;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let sid = kui_ui::eid_hash("demo:keycap-keyboard");
    let compact_id = kui_ui::eid_hash("keycap-layout-compact");
    let letters_id = kui_ui::eid_hash("keycap-layout-letters");

    let fresh = ui.begin_demo("demo:keycap-keyboard:session", false) || g_kb_session != ui.kg_session_id;
    if fresh {
        g_kb = new("keycap-keyboard");
        g_kb.with_listen(KeycapListen.Window);
        g_kb_session = ui.kg_session_id;
    }
    g_kb.with_placeholder(kui::tr(ui, "Type anything", "试着输入文字"));

    var layout_idx: i64 = 0;
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            layout_idx = r.int_val & 1;
        }
    }

    if ui.was_clicked(compact_id) && layout_idx != 0 {
        layout_idx = 0;
        g_kb.set_layout(KeycapLayout.Compact);
    } else if ui.was_clicked(letters_id) && layout_idx != 1 {
        layout_idx = 1;
        g_kb.set_layout(KeycapLayout.Letters);
    }

    let kb_el = g_kb.render(ui);

    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.int_val = layout_idx;
    }

    let compact_lbl = kui::tr(ui, "Compact", "完整");
    let letters_lbl = kui::tr(ui, "Letters", "字母");

    var btn0 = kui_ui::div(ui)
        .id_u64(compact_id)
        .role(kgpui::Role.Button)
        .aria_label(compact_lbl)
        .aria_toggled(if layout_idx == 0 { kgpui::Toggled.True } else { kgpui::Toggled.False })
        .tab_index(0)
        .selected(layout_idx == 0)
        .flex_1()
        .min_w(0.0)
        .h(30.0)
        .rounded(radius)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus);
    if layout_idx == 0 { btn0 = btn0.bg(p.panel); } else { btn0 = btn0.bg(kgpui::transparent_black()); }
    btn0 = btn0.child(
        kui_ui::text_el(ui, compact_lbl)
            .text_size(12.5)
            .font_weight(if layout_idx == 0 { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
            .text_color(if layout_idx == 0 { p.ink } else { p.secondary })
            .whitespace_nowrap()
    );

    var btn1 = kui_ui::div(ui)
        .id_u64(letters_id)
        .role(kgpui::Role.Button)
        .aria_label(letters_lbl)
        .aria_toggled(if layout_idx == 1 { kgpui::Toggled.True } else { kgpui::Toggled.False })
        .tab_index(0)
        .selected(layout_idx == 1)
        .flex_1()
        .min_w(0.0)
        .h(30.0)
        .rounded(radius)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus);
    if layout_idx == 1 { btn1 = btn1.bg(p.panel); } else { btn1 = btn1.bg(kgpui::transparent_black()); }
    btn1 = btn1.child(
        kui_ui::text_el(ui, letters_lbl)
            .text_size(12.5)
            .font_weight(if layout_idx == 1 { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
            .text_color(if layout_idx == 1 { p.ink } else { p.secondary })
            .whitespace_nowrap()
    );

    let switcher = kui_ui::div(ui)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Keyboard layout", "键盘布局"))
        .w(180.0)
        .p(3.0)
        .rounded(radius)
        .bg(p.tray)
        .flex_row()
        .items_center()
        .child(btn0)
        .child(btn1);

    let inner = kui_ui::div(ui)
        .w_full()
        .max_w(546.0)
        .px_pad(12.0)
        .py_pad(36.0)
        .flex_col()
        .items_center()
        .gap(18.0)
        .child(kb_el)
        .child(switcher);

    kui_ui::div(ui)
        .w_full()
        .min_h(520.0)
        .bg(p.stage)
        .flex_col()
        .items_center()
        .justify_center()
        .child(inner)
}
