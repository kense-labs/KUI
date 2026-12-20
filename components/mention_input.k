// MentionInput — Reusable composer with keyboard-selectable people (@) and channel (#) mentions,
// floating FormReveal overlay popup, 0.28s sliding highlight, real cursor-aware trigger scanning,
// CJK trigger boundaries, Unicode-safe token reconciliation, atomic token navigation/deletion,
// auto-growing multiline height, and Enter-to-post / Shift+Enter-newline semantics.
// Exact 1:1 port of KUI registry/src/components/mention_input.rs & apps/story/src/family_story/forms.rs.

namespace kui_mention_input;

import std;
import math;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.editor;
import primitives.form_chrome;

struct Mention {
    id: const u8[:],
    label: const u8[:],
    trigger: u8,
    detail_en: const u8[:] = "",
    detail_zh: const u8[:] = "",
}

enum MentionEvent {
    None,
    Picked,
    Submitted,
}

struct MentionEntry {
    id: u8[..32] = [],
    label: u8[..64] = [],
    trigger: u8 = '@',
    detail_en: u8[..96] = [],
    detail_zh: u8[..96] = [],
}

struct MentionToken {
    id: u8[..32] = [],
    label: u8[..64] = [],
    trigger: u8 = '@',
    start: i64 = 0,
    end: i64 = 0,
}

struct MentionValue {
    text: u8[..256] = [],
    mention_count: i64 = 0,
    mentions: MentionToken[>..] = [],
}

struct MentionInput {
    id_str: u8[..48] = [],
    label: u8[..64] = [],
    show_details: bool = true,
    editor: kui::Editor = kui::Editor { id: 0, .. },
    tokens: MentionToken[..32] = [],
    matches: i64[..64] = [],
    span_active: bool = false,
    span_start: i64 = 0,
    span_end: i64 = 0,
    span_trigger: u8 = '@',
    active: i64 = 0,
    dismissed: bool = false,
    dismissed_start: i64 = -1,
    dismissed_query: u8[..64] = [],
    highlight: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    popup: kui::FormReveal = kui::FormReveal {},
    height_spring: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    height_init: bool = false,
    posted: u8[..256][..16] = [],
    items: MentionEntry[..64] = [],
}

fn copy_32(s: const u8[:]) -> u8[..32] {
    var out: u8[..32] = [];
    let n = min(s.len, 32);
    if n > 0 { out.append(s[0..n]); }
    out
}

fn copy_48(s: const u8[:]) -> u8[..48] {
    var out: u8[..48] = [];
    let n = min(s.len, 48);
    if n > 0 { out.append(s[0..n]); }
    out
}

fn copy_64(s: const u8[:]) -> u8[..64] {
    var out: u8[..64] = [];
    let n = min(s.len, 64);
    if n > 0 { out.append(s[0..n]); }
    out
}

fn copy_96(s: const u8[:]) -> u8[..96] {
    var out: u8[..96] = [];
    let n = min(s.len, 96);
    if n > 0 { out.append(s[0..n]); }
    out
}

fn new_with_id(id_str: const u8[:], label: const u8[:], items_in: const Mention[:]) -> MentionInput {
    let base = kui_ui::eid_hash(id_str);
    var list: MentionEntry[..64] = [];
    let n = min(items_in.len, 64);
    var i: i64 = 0;
    while i < n {
        let it = items_in[i];
        list.push(MentionEntry {
            id: copy_32(it.id),
            label: copy_64(it.label),
            trigger: it.trigger,
            detail_en: copy_96(it.detail_en),
            detail_zh: copy_96(it.detail_zh),
        });
        i += 1;
    }
    var ed = kui::editor_new(str(id_str, "-ed"), kui::InputMode.InlineMulti, "Share an update, @ to mention");
    ed.id = kui_ui::eid_child(base, "editor");
    MentionInput {
        id_str: copy_48(id_str),
        label: copy_64(label),
        show_details: true,
        editor: ed,
        tokens: [],
        matches: [],
        span_active: false,
        span_start: 0,
        span_end: 0,
        span_trigger: '@',
        active: 0,
        dismissed: false,
        dismissed_start: -1,
        dismissed_query: [],
        highlight: kui_ui::slide_snappy(0.0),
        popup: kui::form_reveal_new(false, kui_ui::eid_child(base, "popup")),
        height_spring: kui_ui::slide_snappy(46.0),
        height_init: false,
        posted: [],
        items: list,
    }
}

fn new(label: const u8[:], items_in: const Mention[:]) -> MentionInput {
    new_with_id("mention-input", label, items_in)
}

fn with_details(mi: MentionInput, show: bool = true) -> MentionInput {
    MentionInput { show_details: show, ..mi }
}

fn value(mi: const MentionInput&) -> MentionValue {
    var txt: u8[..256] = [];
    txt.append(mi.editor.text_value());
    var toks: MentionToken[>..] = [];
    toks.resize(mi.tokens.len, MentionToken {});
    var i: i64 = 0;
    while i < mi.tokens.len {
        toks[i] = mi.tokens[i];
        i += 1;
    }
    MentionValue {
        text: txt,
        mention_count: mi.tokens.len,
        mentions: toks,
    }
}

fn lower_ascii(c: u8) -> u8 {
    if c >= 'A' && c <= 'Z' { return c + 32; }
    c
}

fn starts_with_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    var i: i64 = 0;
    while i < needle.len {
        if lower_ascii(hay[i]) != lower_ascii(needle[i]) { return false; }
        i += 1;
    }
    true
}

fn word_starts_with_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    var at_word = true;
    var i: i64 = 0;
    while i < hay.len {
        if hay[i] == ' ' {
            at_word = true;
        } else if at_word {
            at_word = false;
            if i + needle.len <= hay.len && starts_with_ci(hay[i..hay.len], needle) {
                return true;
            }
        }
        i += 1;
    }
    false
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

fn is_ascii_trigger_boundary(c: u8) -> bool {
    c == ' ' || c == '\n' || c == '\t' || c == '(' || c == '[' || c == '{' || c == '"' || c == '\''
}

// Checks both ASCII and CJK opening punctuation / ideographic space immediately before `idx`.
fn is_trigger_boundary_at(txt: const u8[:], idx: i64) -> bool {
    if idx <= 0 { return true; }
    let b = txt[idx - 1];
    if is_ascii_trigger_boundary(b) { return true; }
    if idx >= 3 {
        let b0 = txt[idx - 3];
        let b1 = txt[idx - 2];
        let b2 = txt[idx - 1];
        // （ U+FF08, ， U+FF0C, ： U+FF1A
        if b0 == 0xEF && b1 == 0xBC && (b2 == 0x88 || b2 == 0x8C || b2 == 0x9A) { return true; }
        // 【 U+3010, 。 U+3002, 、 U+3001, ideographic space U+3000
        if b0 == 0xE3 && b1 == 0x80 && (b2 == 0x90 || b2 == 0x82 || b2 == 0x81 || b2 == 0x80) { return true; }
        // “ U+201C, ‘ U+2018
        if b0 == 0xE2 && b1 == 0x80 && (b2 == 0x9C || b2 == 0x98) { return true; }
    }
    false
}

fn sort_tokens(tokens: MentionToken[..32]&) {
    var i: i64 = 1;
    while i < tokens.len {
        let key = tokens[i];
        var j = i - 1;
        while j >= 0 && tokens[j].start > key.start {
            tokens[j + 1] = tokens[j];
            j -= 1;
        }
        tokens[j + 1] = key;
        i += 1;
    }
}

// Reconcile token byte ranges after any text edit (including Unicode insertions/deletions before a token).
fn reconcile_tokens(mi: MentionInput&, prev: const u8[:], next: const u8[:]) {
    if mi.tokens.len == 0 { return; }
    var pref: i64 = 0;
    let min_len = min(prev.len, next.len);
    while pref < min_len && prev[pref] == next[pref] { pref += 1; }
    var suff: i64 = 0;
    let max_suff = min_len - pref;
    while suff < max_suff && prev[prev.len - 1 - suff] == next[next.len - 1 - suff] { suff += 1; }

    let prev_edit_end = prev.len - suff;
    let delta = next.len - prev.len;

    var kept: MentionToken[..32] = [];
    var i: i64 = 0;
    while i < mi.tokens.len {
        let tok = mi.tokens[i];
        var ns = tok.start;
        var ne = tok.end;
        var valid = false;
        if tok.end <= pref {
            valid = true;
        } else if tok.start >= prev_edit_end {
            ns = tok.start + delta;
            ne = tok.end + delta;
            valid = true;
        }
        if valid && ns >= 0 && ne <= next.len && ne > ns && next[ns] == tok.trigger && kept.len < 32 {
            let body = next[(ns + 1)..ne];
            if body == tok.label {
                kept.push(MentionToken {
                    id: tok.id,
                    label: tok.label,
                    trigger: tok.trigger,
                    start: ns,
                    end: ne,
                });
            }
        }
        i += 1;
    }
    sort_tokens(kept);
    mi.tokens = kept;
}

fn avatar_el(ui: kui_ui::Ui&, i: i64) -> kui_ui::El {
    let starts: u32[6] = [0x7c57de, 0x48d9a1, 0x5de67c, 0x66bb60, 0x58b8d9, 0xe575b3];
    let ends: u32[6] = [0xecca56, 0xf560a3, 0xdb69dc, 0xab79ca, 0xe9c86e, 0x63c7cc];
    let idx = i % 6;
    kui_ui::div(ui)
        .size(28.0)
        .flex_none()
        .rounded_full()
        .bg_gradient(kui_ui::rgb(starts[idx]), kui_ui::rgb(ends[idx]), 0.61)
}

fn dismiss_current_span(mi: MentionInput&) {
    let txt = mi.editor.text_value();
    mi.dismissed = true;
    mi.dismissed_start = mi.span_start;
    mi.dismissed_query.resize(0);
    if mi.span_active && mi.span_start >= 0 && mi.span_end <= txt.len && mi.span_end >= mi.span_start {
        let sub = txt[mi.span_start..mi.span_end];
        let n = min(sub.len, 64);
        if n > 0 { mi.dismissed_query.append(sub[0..n]); }
    }
    mi.span_active = false;
    mi.matches.resize(0);
}

fn sync_matches(mi: MentionInput&, ui: const kui_ui::Ui&) {
    let txt = mi.editor.text_value();
    let pos = min(txt.len, max(0, mi.editor.cursor));
    mi.span_active = false;
    mi.matches.resize(0);

    // Scan backwards from real caret position `pos` for '@' or '#' without intervening whitespace
    var trig_idx: i64 = -1;
    var trig_ch: u8 = 0;
    var i = pos - 1;
    while i >= 0 {
        let ch = txt[i];
        if ch == ' ' || ch == '\n' || ch == '\t' { break; }
        if ch == '@' || ch == '#' {
            trig_idx = i;
            trig_ch = ch;
            break;
        }
        i -= 1;
    }

    if trig_idx >= 0 {
        let boundary_ok = is_trigger_boundary_at(txt, trig_idx);
        var inside_token = false;
        var ti: i64 = 0;
        while ti < mi.tokens.len {
            if mi.tokens[ti].start <= trig_idx && mi.tokens[ti].end >= pos {
                inside_token = true;
                break;
            }
            ti += 1;
        }
        if boundary_ok && !inside_token {
            let span_sub = txt[trig_idx..pos];
            if mi.dismissed && mi.dismissed_start == trig_idx && mi.dismissed_query == span_sub {
                return;
            }
            mi.dismissed = false;
            mi.span_active = true;
            mi.span_start = trig_idx;
            mi.span_end = pos;
            mi.span_trigger = trig_ch;
            let q = txt[(trig_idx + 1)..pos];

            // Collect matches ranked 0..3 like upstream
            var rank: i64 = 0;
            while rank < 4 {
                var j: i64 = 0;
                while j < mi.items.len {
                    let it = mi.items[j];
                    if it.trigger == trig_ch {
                        let detail = kui::tr(ui, it.detail_en, it.detail_zh);
                        var r_hit: i64 = -1;
                        if starts_with_ci(it.label, q) { r_hit = 0; }
                        else if word_starts_with_ci(it.label, q) || starts_with_ci(it.id, q) { r_hit = 1; }
                        else if contains_ci(it.label, q) || contains_ci(it.id, q) { r_hit = 2; }
                        else if contains_ci(detail, q) { r_hit = 3; }
                        if r_hit == rank && mi.matches.len < 64 {
                            mi.matches.push(j);
                        }
                    }
                    j += 1;
                }
                rank += 1;
            }
            if mi.active >= mi.matches.len { mi.active = 0; }
        }
    } else {
        mi.dismissed = false;
    }
}

fn pick_item(mi: MentionInput&, item_idx: i64, ui: kui_ui::Ui&) {
    if !mi.span_active || item_idx < 0 || item_idx >= mi.items.len { return; }
    let item = mi.items[item_idx];
    var prev: u8[..256] = [];
    prev.append(mi.editor.text_value());

    let span_s = min(mi.span_start, prev.len);
    let span_e = min(mi.span_end, prev.len);
    let already_spaced = span_e < prev.len && (prev[span_e] == ' ' || prev[span_e] == '\n' || prev[span_e] == '\t');

    var rep: u8[..256] = [];
    rep.push(item.trigger);
    let lbl_n = min(255 - rep.len, item.label.len);
    if lbl_n > 0 { rep.append(item.label[0..lbl_n]); }
    let tok_start = span_s;
    let tok_end = span_s + rep.len;
    if !already_spaced && rep.len < 256 { rep.push(' '); }

    mi.editor.editor_replace(span_s, span_e, rep);
    if already_spaced && mi.editor.cursor < mi.editor.value.len {
        mi.editor.cursor += 1;
    }

    reconcile_tokens(mi, prev, mi.editor.text_value());

    if tok_end <= mi.editor.value.len && mi.tokens.len < 32 {
        mi.tokens.push(MentionToken {
            id: item.id,
            label: item.label,
            trigger: item.trigger,
            start: tok_start,
            end: tok_end,
        });
        sort_tokens(mi.tokens);
    }
    mi.span_active = false;
    mi.matches.resize(0);
    mi.active = 0;
    ui.set_focus(mi.editor.id, false);
}

fn trigger_insert(mi: MentionInput&, kind: u8, ui: kui_ui::Ui&) {
    mi.dismissed = false;
    var prev: u8[..256] = [];
    prev.append(mi.editor.text_value());
    let cur = min(prev.len, max(0, mi.editor.cursor));
    var ins: u8[..4] = [];
    if cur > 0 && !is_trigger_boundary_at(prev, cur) {
        ins.push(' ');
    }
    ins.push(kind);
    mi.editor.editor_replace(cur, cur, ins);
    reconcile_tokens(mi, prev, mi.editor.text_value());
    ui.set_focus(mi.editor.id, false);
    mi.sync_matches(ui);
}

fn post_update(mi: MentionInput&, ui: kui_ui::Ui&) -> bool {
    let cur = mi.editor.text_value();
    var has_nonspace = false;
    var i: i64 = 0;
    while i < cur.len {
        let b = cur[i];
        if b != ' ' && b != '\t' && b != '\n' { has_nonspace = true; break; }
        i += 1;
    }
    if !has_nonspace { return false; }
    var msg: u8[..256] = [];
    msg.append(cur);
    if mi.posted.len >= 16 {
        var pi: i64 = 0;
        while pi < 15 {
            mi.posted[pi] = mi.posted[pi + 1];
            pi += 1;
        }
        mi.posted[15] = msg;
    } else {
        mi.posted.push(msg);
    }
    mi.tokens.resize(0);
    mi.editor.set_text("");
    mi.span_active = false;
    mi.matches.resize(0);
    ui.set_focus(mi.editor.id, false);
    true
}

fn count_composer_rows(txt: const u8[:], avail_w: f32) -> i64 {
    if txt.len == 0 { return 1; }
    let w = max(80.0, avail_w);
    var rows: i64 = 0;
    var start: i64 = 0;
    var i: i64 = 0;
    while i <= txt.len {
        if i == txt.len || txt[i] == '\n' {
            let line = txt[start..i];
            let lw = kui_ui::measure_text_width(line, 16.0);
            let wrapped = max(1, ceil(lw / w) as i64);
            rows += wrapped;
            start = i + 1;
        }
        i += 1;
    }
    max(1, min(8, rows))
}

fn render_rich_composer_text(mi: const MentionInput&, ui: kui_ui::Ui&, p: kui::Paint, focused: bool) -> kui_ui::El {
    let txt = mi.editor.text_value();
    let caret_op: f32 = if focused {
        kui::editor_caret_opacity(ui, mi.editor.id, mi.editor.cursor, txt.len)
    } else {
        0.0
    };
    if txt.len == 0 {
        var row = kui_ui::div(ui).relative().flex_row().items_center().w_full().min_h(23.0);
        if focused {
            row = row.child(kui_ui::div(ui).absolute().left(0.0).top(2.0).w(1.5).h(19.0).bg(p.ink).opacity(caret_op));
        }
        return row.child(
            kui_ui::text_el(ui, mi.editor.placeholder)
                .relative()
                .left(if focused { 3.0 } else { 0.0 })
                .text_size(16.0)
                .line_height(23.0)
                .text_color(p.faint)
        );
    }

    let caret_pos = min(txt.len, max(0, mi.editor.cursor));
    var col = kui_ui::div(ui).w_full().flex_col();
    if focused && mi.editor.select_all {
        col = col.bg(p.focus.opacity(0.18)).rounded(4.0);
    }

    // Split on '\n' so Shift+Enter produces genuine multiline rows with inline pills & exact caret
    var line_start: i64 = 0;
    var i: i64 = 0;
    while i <= txt.len {
        if i == txt.len || txt[i] == '\n' {
            let line_end = i;
            let caret_on_line = focused && !mi.editor.select_all && caret_pos >= line_start && caret_pos <= line_end;
            var line_row = kui_ui::div(ui).relative().w_full().min_h(23.0).flex_row().flex_wrap().items_center();

            var seg = line_start;
            var ti: i64 = 0;
            while ti < mi.tokens.len {
                let tok = mi.tokens[ti];
                if tok.start >= line_start && tok.end <= line_end && tok.start >= seg {
                    if tok.start > seg {
                        let pre = txt[seg..tok.start];
                        if caret_on_line && caret_pos >= seg && caret_pos <= tok.start {
                            let c_left = txt[seg..caret_pos];
                            let c_right = txt[caret_pos..tok.start];
                            if c_left.len > 0 {
                                line_row = line_row.child(kui_ui::text_el(ui, c_left).text_size(16.0).line_height(23.0).text_color(p.ink));
                            }
                            line_row = line_row.child(kui_ui::div(ui).w(1.5).h(19.0).flex_none().bg(p.ink).opacity(caret_op));
                            if c_right.len > 0 {
                                line_row = line_row.child(kui_ui::text_el(ui, c_right).text_size(16.0).line_height(23.0).text_color(p.ink));
                            }
                        } else {
                            line_row = line_row.child(kui_ui::text_el(ui, pre).text_size(16.0).line_height(23.0).text_color(p.ink));
                        }
                    } else if caret_on_line && caret_pos == tok.start {
                        line_row = line_row.child(kui_ui::div(ui).w(1.5).h(19.0).flex_none().bg(p.ink).opacity(caret_op));
                    }
                    let pill_bg = p.ink.opacity(if tok.trigger == '@' { 0.14 } else { 0.08 });
                    line_row = line_row.child(
                        kui_ui::div(ui)
                            .px_pad(3.0)
                            .rounded(4.0)
                            .bg(pill_bg)
                            .child(
                                kui_ui::text_el(ui, txt[tok.start..tok.end])
                                    .text_size(16.0)
                                    .line_height(23.0)
                                    .font_medium()
                                    .text_color(p.ink)
                                    .whitespace_nowrap()
                            )
                    );
                    seg = tok.end;
                }
                ti += 1;
            }

            if seg < line_end {
                if caret_on_line && caret_pos >= seg && caret_pos <= line_end {
                    let c_left = txt[seg..caret_pos];
                    let c_right = txt[caret_pos..line_end];
                    if c_left.len > 0 {
                        line_row = line_row.child(kui_ui::text_el(ui, c_left).text_size(16.0).line_height(23.0).text_color(p.ink));
                    }
                    line_row = line_row.child(kui_ui::div(ui).w(1.5).h(19.0).flex_none().bg(p.ink).opacity(caret_op));
                    if c_right.len > 0 {
                        line_row = line_row.child(kui_ui::text_el(ui, c_right).text_size(16.0).line_height(23.0).text_color(p.ink));
                    }
                } else {
                    line_row = line_row.child(kui_ui::text_el(ui, txt[seg..line_end]).text_size(16.0).line_height(23.0).text_color(p.ink));
                }
            } else if caret_on_line && caret_pos == line_end {
                line_row = line_row.child(kui_ui::div(ui).w(1.5).h(19.0).flex_none().bg(p.ink).opacity(caret_op));
            } else if line_start == line_end {
                line_row = line_row.child(kui_ui::div(ui).h(23.0));
            }

            col = col.child(line_row);
            line_start = i + 1;
        }
        i += 1;
    }
    col
}

fn render(mi: MentionInput&, ui: kui_ui::Ui&) -> kui_ui::El, MentionEvent {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(mi.id_str);
    let composer_id = kui_ui::eid_child(base, "composer");
    let trig_at_id = kui_ui::eid_child(base, "trigger-at");
    let trig_hash_id = kui_ui::eid_child(base, "trigger-hash");
    let post_id = kui_ui::eid_child(base, "post");

    if mi.editor.id == 0 {
        mi.editor.id = kui_ui::eid_child(base, "editor");
        mi.editor.mode = kui::InputMode.InlineMulti;
    }
    if mi.popup.panel_id == 0 {
        mi.popup = kui::form_reveal_new(false, kui_ui::eid_child(base, "popup"));
    }
    mi.popup.bind_anchor(mi.editor.id);

    var out_ev = MentionEvent.None;
    mi.editor.placeholder = kui::tr(ui, "Share an update, @ to mention", "分享动态，输入 @ 提及成员");

    // Outside-click dismiss for floating suggestion popup
    if mi.span_active {
        let cb = ui.bounds_of(composer_id);
        let pb = ui.bounds_of(mi.popup.panel_id);
        let has_b = (cb.size.width > 0.0 || cb.size.height > 0.0) || (pb.size.width > 0.0 || pb.size.height > 0.0);
        if has_b && ui.mouse_down_outside2(cb, pb) {
            mi.dismiss_current_span();
        }
    }

    // Handle trigger toolbar clicks
    if ui.was_clicked(trig_at_id) {
        mi.trigger_insert('@', ui);
    }
    if ui.was_clicked(trig_hash_id) {
        mi.trigger_insert('#', ui);
    }

    // Handle keyboard navigation when suggestion list is open, plus atomic token Backspace/Delete/Left/Right
    var consumed_key = false;
    if ui.is_focused(mi.editor.id) {
        if mi.span_active && mi.matches.len > 0 {
            var ei: i64 = 0;
            while ei < ui.events.len {
                let ev = ui.events[ei];
                if ev.kind == kui_ui::UiEventKind.KeyDown {
                    let k = ui.event_key_name(ev);
                    if k == "Up" {
                        let n = mi.matches.len;
                        mi.active = (mi.active + n - 1) % n;
                        consumed_key = true;
                        break;
                    } else if k == "Down" {
                        let n = mi.matches.len;
                        mi.active = (mi.active + 1) % n;
                        consumed_key = true;
                        break;
                    } else if k == "Tab" || ((k == "Return" || k == "Enter") && !ev.shift) {
                        mi.pick_item(mi.matches[mi.active], ui);
                        out_ev = MentionEvent.Picked;
                        consumed_key = true;
                        break;
                    } else if k == "Escape" {
                        mi.dismiss_current_span();
                        consumed_key = true;
                        break;
                    }
                }
                ei += 1;
            }
        }

        // Atomic token operations when no suggestion key consumed
        if !consumed_key && !mi.editor.select_all && mi.tokens.len > 0 {
            let cur = min(mi.editor.value.len, max(0, mi.editor.cursor));
            var ei: i64 = 0;
            while ei < ui.events.len {
                let ev = ui.events[ei];
                if ev.kind == kui_ui::UiEventKind.KeyDown {
                    let k = ui.event_key_name(ev);
                    if k == "Backspace" {
                        var ti: i64 = 0;
                        while ti < mi.tokens.len {
                            let tok = mi.tokens[ti];
                            if cur > tok.start && cur <= tok.end {
                                var prev: u8[..256] = [];
                                prev.append(mi.editor.text_value());
                                mi.editor.editor_replace(tok.start, tok.end, "");
                                reconcile_tokens(mi, prev, mi.editor.text_value());
                                mi.sync_matches(ui);
                                consumed_key = true;
                                break;
                            }
                            ti += 1;
                        }
                    } else if k == "Delete" {
                        var ti: i64 = 0;
                        while ti < mi.tokens.len {
                            let tok = mi.tokens[ti];
                            if cur >= tok.start && cur < tok.end {
                                var prev: u8[..256] = [];
                                prev.append(mi.editor.text_value());
                                mi.editor.editor_replace(tok.start, tok.end, "");
                                reconcile_tokens(mi, prev, mi.editor.text_value());
                                mi.sync_matches(ui);
                                consumed_key = true;
                                break;
                            }
                            ti += 1;
                        }
                    } else if k == "Left" {
                        var ti: i64 = 0;
                        while ti < mi.tokens.len {
                            let tok = mi.tokens[ti];
                            if cur > tok.start && cur <= tok.end {
                                mi.editor.cursor = tok.start;
                                mi.sync_matches(ui);
                                consumed_key = true;
                                break;
                            }
                            ti += 1;
                        }
                    } else if k == "Right" {
                        var ti: i64 = 0;
                        while ti < mi.tokens.len {
                            let tok = mi.tokens[ti];
                            if cur >= tok.start && cur < tok.end {
                                mi.editor.cursor = tok.end;
                                mi.sync_matches(ui);
                                consumed_key = true;
                                break;
                            }
                            ti += 1;
                        }
                    }
                }
                if consumed_key { break; }
                ei += 1;
            }
        }
    }

    if !consumed_key {
        var prev_txt: u8[..256] = [];
        prev_txt.append(mi.editor.text_value());
        let prev_cursor = mi.editor.cursor;
        let ed_ev = mi.editor.handle_input(ui);
        if ed_ev == kui::EditEvent.Changed {
            reconcile_tokens(mi, prev_txt, mi.editor.text_value());
            mi.sync_matches(ui);
        } else if ed_ev == kui::EditEvent.Submitted {
            if mi.post_update(ui) { out_ev = MentionEvent.Submitted; }
        } else if ed_ev == kui::EditEvent.Cancelled {
            mi.dismiss_current_span();
        } else if mi.editor.cursor != prev_cursor {
            mi.sync_matches(ui);
        }
    }

    // Check clicks/hover on suggestion rows
    if mi.span_active {
        var pos: i64 = 0;
        while pos < mi.matches.len {
            let item_idx = mi.matches[pos];
            let opt_id = kui_ui::eid_index(kui_ui::eid_child(base, "mention-opt"), item_idx);
            if ui.was_clicked(opt_id) {
                mi.pick_item(item_idx, ui);
                out_ev = MentionEvent.Picked;
                break;
            }
            if ui.is_hovered(opt_id) && mi.active != pos {
                mi.active = pos;
            }
            pos += 1;
        }
    }

    if ui.was_clicked(post_id) {
        if mi.post_update(ui) { out_ev = MentionEvent.Submitted; }
    }

    let focused = ui.is_focused(mi.editor.id);
    let txt = mi.editor.text_value();
    var blank = true;
    var bi: i64 = 0;
    while bi < txt.len {
        let b = txt[bi];
        if b != ' ' && b != '\t' && b != '\n' { blank = false; break; }
        bi += 1;
    }

    // Auto-grow height (23 + 23*rows, 46px 1-line up to 8 rows, 0.24s spring)
    let fb = ui.bounds_of(mi.editor.id);
    let text_avail_w = if fb.size.width > 40.0 { fb.size.width - 28.0 } else { min(470.0, max(160.0, ui.viewport_w - 60.0)) };
    let rows = count_composer_rows(txt, text_avail_w);
    let target_h: f32 = 23.0 + 23.0 * rows;
    if !mi.height_init {
        mi.height_spring.reset(target_h);
        mi.height_init = true;
    } else {
        mi.height_spring.duration(target_h, 0.24, rm);
    }
    let cur_h, h_active = mi.height_spring.value(rm);
    if h_active { ui.request_animation_frame(); }

    let field_box = kui_ui::div(ui)
        .id_u64(mi.editor.id)
        .role(kgpui::Role.MultilineTextInput)
        .aria_label(kui::tr(ui, mi.label, "撰写动态"))
        .tab_index(0)
        .w_full()
        .h(max(46.0, cur_h))
        .px_pad(14.0)
        .py_pad(11.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(if ui.is_focus_visible(mi.editor.id) { p.faint } else { p.line })
        .overflow_y_scroll()
        .cursor_text()
        .flex_col()
        .child(mi.render_rich_composer_text(ui, p, focused));

    let at_lbl = kui::tr(ui, "Mention someone", "提及成员");
    let hash_lbl = kui::tr(ui, "Add a channel", "添加频道");
    let post_lbl = kui::tr(ui, "Post", "发布");

    let at_btn = kui_ui::div(ui)
        .id_u64(trig_at_id)
        .role(kgpui::Role.Button)
        .aria_label(at_lbl)
        .tab_index(0)
        .flex_none()
        .size(34.0)
        .rounded(r)
        .hover_bg(p.hover)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, "@").text_size(18.0).text_color(p.secondary));

    let hash_btn = kui_ui::div(ui)
        .id_u64(trig_hash_id)
        .role(kgpui::Role.Button)
        .aria_label(hash_lbl)
        .tab_index(0)
        .flex_none()
        .size(34.0)
        .rounded(r)
        .hover_bg(p.hover)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, "#").text_size(18.0).text_color(p.secondary));

    var post_btn = kui_ui::div(ui)
        .id_u64(post_id)
        .role(kgpui::Role.Button)
        .aria_label(post_lbl)
        .tab_index(if blank { -1 } else { 0 })
        .disabled(blank)
        .flex_none()
        .h(34.0)
        .px_pad(12.0)
        .gap(6.0)
        .rounded(r)
        .bg(if blank { p.stage } else { p.bright })
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, post_lbl).text_size(14.0).font_medium().text_color(if blank { p.faint } else { p.inverse }).whitespace_nowrap())
        .child(kui_ui::text_el(ui, "↑").text_size(16.0).text_color(if blank { p.faint } else { p.inverse }));
    if !blank { post_btn = post_btn.cursor_pointer().focus_ring(p.focus); }

    let bar = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .gap(4.0)
        .child(at_btn)
        .child(hash_btn)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .ml(6.0)
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Enter to post", "回车发布"))
                        .text_size(12.0)
                        .text_color(p.faint)
                        .whitespace_nowrap()
                )
        )
        .child(post_btn);

    let composer_card = kui_ui::div(ui)
        .id_u64(composer_id)
        .w_full()
        .p(12.0)
        .gap(8.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .child(field_box)
        .child(bar);

    var out = kui::form_section(ui, 522.0)
        .relative()
        .id_u64(base)
        .child(composer_card);

    // Floating FormReveal suggestion popup with real 0.28s sliding highlight bar
    let pop_t = mi.popup.sample(ui, mi.span_active, 0.26, 0.126);
    if mi.span_active || pop_t > 0.0 {
        mi.highlight.duration(mi.active, 0.28, rm);
        let hv, ha = mi.highlight.value(rm);
        if ha { ui.request_animation_frame(); }

        var max_row_w: f32 = 160.0;
        var wi: i64 = 0;
        while wi < mi.matches.len {
            let item = mi.items[mi.matches[wi]];
            let lw = kui::label_advance(item.label, 14.0) + 56.0;
            if lw > max_row_w { max_row_w = lw; }
            if mi.show_details {
                let det = kui::tr(ui, item.detail_en, item.detail_zh);
                let dw = kui::label_advance(det, 12.0) + 56.0;
                if dw > max_row_w { max_row_w = dw; }
            }
            wi += 1;
        }
        let pop_w = min(272.0, max_row_w + 30.0);

        var rows_box = kui_ui::div(ui).relative().w_full().flex_col().gap(0.0);
        if mi.matches.len == 0 {
            rows_box = rows_box.child(
                kui_ui::div(ui)
                    .p(10.0)
                    .child(kui_ui::text_el(ui, kui::tr(ui, "No matches", "没有匹配结果")).text_size(12.5).text_color(p.faint))
            );
        } else {
            // Real animated sliding highlight (0.28s) behind rows!
            rows_box = rows_box.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(0.0)
                    .right(0.0)
                    .top(50.0 * hv)
                    .h(50.0)
                    .rounded(r)
                    .bg(p.hover)
            );
            var pos: i64 = 0;
            while pos < mi.matches.len {
                let item_idx = mi.matches[pos];
                let item = mi.items[item_idx];
                let opt_id = kui_ui::eid_index(kui_ui::eid_child(base, "mention-opt"), item_idx);
                let is_act = mi.active == pos;
                let detail = kui::tr(ui, item.detail_en, item.detail_zh);

                let leading = if item.trigger == '@' {
                    avatar_el(ui, item_idx)
                } else {
                    kui_ui::div(ui)
                        .size(28.0)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui_ui::text_el(ui, "#").text_size(20.0).text_color(p.secondary))
                };

                var info = kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .flex_col()
                    .gap(1.0)
                    .child(
                        kui_ui::text_el(ui, item.label)
                            .text_size(14.0)
                            .font_medium()
                            .text_color(p.ink)
                            .truncate()
                    );
                if mi.show_details && detail.len > 0 {
                    info = info.child(
                        kui_ui::text_el(ui, detail)
                            .text_size(12.0)
                            .text_color(p.faint)
                            .truncate()
                    );
                }

                let opt = kui_ui::div(ui)
                    .id_u64(opt_id)
                    .role(kgpui::Role.ListBoxOption)
                    .aria_label(item.label)
                    .selected(is_act)
                    .tab_index(-1)
                    .w_full()
                    .h(50.0)
                    .px_pad(9.0)
                    .gap(10.0)
                    .rounded(r)
                    .cursor_pointer()
                    .flex_row()
                    .items_center()
                    .child(leading)
                    .child(info);
                rows_box = rows_box.child(opt);
                pos += 1;
            }
        }

        let list = kui::form_panel(ui)
            .id_u64(kui_ui::eid_child(base, "mention-results"))
            .role(kgpui::Role.ListBox)
            .aria_label(kui::tr(ui, "Mention suggestions", "提及候选项"))
            .w_full()
            .p(6.0)
            .gap(0.0)
            .shadow_md()
            .child(rows_box);

        let rb = ui.bounds_of(base);
        let p_origin = if rb.size.width > 0.0 || rb.size.height > 0.0 {
            rb.origin
        } else {
            kgpui::Point { x: -1000000.0, y: -1000000.0 }
        };
        let pop_el = kui::form_reveal_popup(mi.popup, ui, list, pop_t, mi.span_active, pop_w, 220.0, 4.0, p_origin);
        out = out.child(pop_el);
    }

    // Recent posted updates
    if mi.posted.len > 0 {
        let start_p = if mi.posted.len > 3 { mi.posted.len - 3 } else { 0 };
        var pi = start_p;
        while pi < mi.posted.len {
            out = out.child(
                kui_ui::div(ui)
                    .w_full()
                    .max_w(470.0)
                    .px_pad(14.0)
                    .py_pad(10.0)
                    .rounded(r)
                    .bg(p.panel)
                    .border_1()
                    .border_color(p.line)
                    .child(kui_ui::text_el(ui, mi.posted[pi]).text_size(14.0).text_color(p.ink))
            );
            pi += 1;
        }
    }

    return out, out_ev;
}

var mi_demos: MentionInput[24] = [MentionInput {}; 24];

fn init_demo_roster(mi: MentionInput&) {
    let roster: Mention[10] = [
        Mention { id: "emma", label: "Emma Collins", trigger: '@', detail_en: "Product designer", detail_zh: "产品设计师" },
        Mention { id: "marcus", label: "Marcus Johnson", trigger: '@', detail_en: "Frontend engineer", detail_zh: "前端工程师" },
        Mention { id: "jasmine", label: "Jasmine Brooks", trigger: '@', detail_en: "Design lead", detail_zh: "设计负责人" },
        Mention { id: "olivia", label: "Olivia Bennett", trigger: '@', detail_en: "Platform engineer", detail_zh: "平台工程师" },
        Mention { id: "sofia", label: "Sofia Ramirez", trigger: '@', detail_en: "Operations lead", detail_zh: "运营负责人" },
        Mention { id: "ryan", label: "Ryan Sullivan", trigger: '@', detail_en: "Account executive", detail_zh: "客户经理" },
        Mention { id: "launch", label: "launch", trigger: '#', detail_en: "Release planning", detail_zh: "发布计划" },
        Mention { id: "design", label: "design", trigger: '#', detail_en: "Design reviews", detail_zh: "设计评审" },
        Mention { id: "engineering", label: "engineering", trigger: '#', detail_en: "Engineering updates", detail_zh: "工程动态" },
        Mention { id: "general", label: "general", trigger: '#', detail_en: "Workspace announcements", detail_zh: "工作区公告" },
    ];
    mi = new_with_id("mention-input", "Write an update", roster);
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = max(0, min(23, ui.preview_slot));
    let g_mi .= mi_demos[slot];

    if ui.begin_demo("demo:mention_input:session") {
        init_demo_roster(g_mi);
    }
    let el, _ = g_mi.render(ui);
    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .justify_center()
        .child(el)
}
