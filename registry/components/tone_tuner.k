// ToneTuner — Host-driven tone adjuster for an editable multiline draft with persistent
// Formality/Detail sliders, voice presets, 220ms debounce, LCS word diff highlights,
// stale-result guards, copy/stop/retry, and full ARIA.
// Exact 1:1 pure-K port of KUI registry/src/components/tone_tuner.rs
// and apps/story/src/extra_story/tone_tuner.rs.

namespace kui_tone_tuner;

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
import primitives.brand_mark;
import primitives.clipboard;
import primitives.editor;
import components.slider;

enum VoiceTone {
    Neutral,
    Friendly,
    Confident,
    Empathetic,
}

struct ToneSettings {
    formality: i64 = 1,
    detail: i64 = 1,
    voice: VoiceTone = VoiceTone.Neutral,
}

enum ToneStatus {
    Original,
    Waiting,
    Rewriting,
    Rewritten,
    Stopped,
    Error,
}

enum ToneTunerEventKind {
    None,
    Settings,
    Rewrite,
    Cancel,
    Changed,
    Rewritten,
    CopyResult,
}

struct ToneTunerEvent {
    kind: ToneTunerEventKind = ToneTunerEventKind.None,
    ticket: u64 = 0,
    settings: ToneSettings = ToneSettings {},
    copy_ok: bool = false,
}

struct RequestGate {
    serial: u64 = 0,
    has_active: bool = false,
    active: u64 = 0,
}

fn gate_begin(g: RequestGate&) -> u64 {
    g.serial += 1;
    g.has_active = true;
    g.active = g.serial;
    g.serial
}

fn gate_cancel(g: RequestGate&) -> u64, bool {
    if !g.has_active { return 0, false; }
    let tk = g.active;
    g.has_active = false;
    g.active = 0;
    return tk, true;
}

fn gate_settle(g: RequestGate&, ticket: u64) -> bool {
    if g.has_active && g.active == ticket {
        g.has_active = false;
        g.active = 0;
        return true;
    }
    false
}

struct DiffRun {
    start: i64 = 0,
    len: i64 = 0,
    changed: bool = false,
}

fn is_ascii_alnum(b: u8) -> bool {
    (b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z') || (b >= '0' && b <= '9')
}

fn is_word_cp(cp: u32) -> bool {
    if cp < 128 { return is_ascii_alnum(cp as u8); }
    // Treat CJK & non-ASCII letters/ideographs as word characters, excluding common CJK punct
    if cp == 0x3000 || cp == 0x3001 || cp == 0x3002 || cp == 0xff0c || cp == 0xff01
        || cp == 0xff1f || cp == 0xff1a || cp == 0xff1b || cp == 0x2013 || cp == 0x2014
        || cp == 0x2018 || cp == 0x2019 || cp == 0x201c || cp == 0x201d {
        return false;
    }
    true
}

fn is_cjk(cp: u32) -> bool {
    (cp >= 0x4e00 && cp <= 0x9fff) || (cp >= 0x3400 && cp <= 0x4dbf)
}

struct TokenSpan {
    start: i64 = 0,
    end: i64 = 0,
    alnum: bool = false,
}

fn split_word_spans(text: const u8[:]) -> TokenSpan[>..] {
    var spans: TokenSpan[>..] = [];
    var off: i64 = 0;
    while off < text.len {
        let cp, nxt = kui_ui::utf8_next(text, off);
        let step = if nxt > off { nxt } else { off + 1 };
        if is_cjk(cp) {
            spans.push(TokenSpan { start: off, end: step, alnum: true });
            off = step;
        } else if is_word_cp(cp) {
            let s = off;
            off = step;
            while off < text.len {
                let cp2, nxt2 = kui_ui::utf8_next(text, off);
                if !is_word_cp(cp2) || is_cjk(cp2) { break; }
                off = if nxt2 > off { nxt2 } else { off + 1 };
            }
            spans.push(TokenSpan { start: s, end: off, alnum: true });
        } else {
            spans.push(TokenSpan { start: off, end: step, alnum: false });
            off = step;
        }
    }
    spans
}

// LCS word-level diff preserving exact UTF-8 byte lengths, with >350-token guard.
fn changed_words(original: const u8[:], edited: const u8[:]) -> DiffRun[>..] {
    var out: DiffRun[>..] = [];
    let a = split_word_spans(original);
    let b = split_word_spans(edited);
    if a.len > 350 || b.len > 350 {
        out.push(DiffRun { start: 0, len: edited.len, changed: false });
        return out;
    }
    let an = a.len;
    let bn = b.len;
    let stride = bn + 1;
    var table: i32[>..] = [];
    table.resize((an + 1) * stride, 0);

    var i = an - 1;
    while i >= 0 {
        var j = bn - 1;
        while j >= 0 {
            let sa = original[a[i].start..a[i].end];
            let sb = edited[b[j].start..b[j].end];
            if sa == sb {
                table[i * stride + j] = 1 + table[(i + 1) * stride + j + 1];
            } else {
                let d1 = table[(i + 1) * stride + j];
                let d2 = table[i * stride + j + 1];
                table[i * stride + j] = if d1 >= d2 { d1 } else { d2 };
            }
            j -= 1;
        }
        i -= 1;
    }

    var kept: bool[>..] = [];
    kept.resize(bn, false);
    i = 0;
    var j: i64 = 0;
    while i < an && j < bn {
        let sa = original[a[i].start..a[i].end];
        let sb = edited[b[j].start..b[j].end];
        if sa == sb {
            kept[j] = true;
            i += 1;
            j += 1;
        } else if table[(i + 1) * stride + j] >= table[i * stride + j + 1] {
            i += 1;
        } else {
            j += 1;
        }
    }

    out.resize(bn, DiffRun {});
    j = 0;
    while j < bn {
        out[j] = DiffRun {
            start: b[j].start,
            len: b[j].end - b[j].start,
            changed: !kept[j] && b[j].alnum,
        };
        j += 1;
    }
    out
}

fn can_apply(
    has_active: bool,
    active: u64,
    incoming: u64,
    req_rev: u64,
    rev: u64,
    req_draft: const u8[:],
    current: const u8[:],
) -> bool {
    has_active && active == incoming && rev == req_rev && req_draft == current
}

fn count_words(text: const u8[:]) -> i64 {
    let spans = split_word_spans(text);
    var cnt: i64 = 0;
    var i: i64 = 0;
    while i < spans.len {
        if spans[i].alnum { cnt += 1; }
        i += 1;
    }
    cnt
}

struct ToneTuner {
    label: u8[..64] = [],
    has_recipient: bool = false,
    recipient_name: u8[..64] = [],
    recipient_subject: u8[..128] = [],
    model: u8[..64] = [],
    editor: kui::LongEditor = kui::LongEditor { id: 0, .. },
    sl_formality: kui_slider::Slider = kui_slider::Slider { id_str: "tone-sl-formality", label: "Formality", .. },
    sl_detail: kui_slider::Slider = kui_slider::Slider { id_str: "tone-sl-detail", label: "Detail", .. },
    sliders_ready: bool = false,
    settings: ToneSettings = ToneSettings {},
    source: u8[..4096] = [],
    rendered: u8[..4096] = [],
    revision: u64 = 0,
    requested_revision: u64 = 0,
    requested_draft: u8[..4096] = [],
    gate: RequestGate = RequestGate {},
    wait_pending: bool = false,
    wait_at: f64 = 0.0,
    status: ToneStatus = ToneStatus.Original,
    error: u8[..160] = [],
    changes_count: i64 = 0,
    show_changes: bool = true,
    changes_motion: kui_ui::Slide = kui_ui::Slide {},
    copying: bool = false,
    copied_state: i64 = 0,
    last_event: ToneTunerEvent = ToneTunerEvent {},
    // Demo-only simulation state
    demo_zh: bool = false,
    demo_rewrite_tk: u64 = 0,
    demo_rewrite_at: f64 = 0.0,
    demo_rewrite_settings: ToneSettings = ToneSettings {},
}

fn cpy64(dst: u8[..64]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 64) { dst.push(s[i]); i += 1; } }
fn cpy128(dst: u8[..128]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 128) { dst.push(s[i]); i += 1; } }
fn cpy160(dst: u8[..160]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 160) { dst.push(s[i]); i += 1; } }
fn cpy4096(dst: u8[..4096]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 4096) { dst.push(s[i]); i += 1; } }

fn init_sliders(st: ToneTuner&) {
    st.sl_formality = kui_slider::new("tone-sl-formality", "Formality", 0.0, 2.0, 1.0, kui_slider::SlideValue { low: st.settings.formality });
    st.sl_detail = kui_slider::new("tone-sl-detail", "Detail", 0.0, 2.0, 1.0, kui_slider::SlideValue { low: st.settings.detail });
    st.sliders_ready = true;
}

fn sync_slider_values(st: ToneTuner&) {
    if !st.sliders_ready { init_sliders(st); return; }
    let _ = kui_slider::set_low(st.sl_formality, st.settings.formality);
    let _ = kui_slider::set_low(st.sl_detail, st.settings.detail);
}

fn new(label: const u8[:], text: const u8[:]) -> ToneTuner {
    var st = ToneTuner {
        editor: kui::long_editor_new("tone-draft", kui::InputMode.Multi, label),
        settings: ToneSettings { formality: 1, detail: 1, voice: VoiceTone.Neutral },
        status: ToneStatus.Original,
        show_changes: true,
        changes_motion: kui_ui::slide_new(1.0),
        ..
    };
    cpy64(st.label, label);
    kui::long_set_text(st.editor, text);
    cpy4096(st.source, text);
    cpy4096(st.rendered, text);
    init_sliders(st);
    st
}

fn with_recipient(st: ToneTuner, name: const u8[:], subject: const u8[:]) -> ToneTuner {
    var out = st;
    out.has_recipient = true;
    cpy64(out.recipient_name, name);
    cpy128(out.recipient_subject, subject);
    out
}

fn with_model(st: ToneTuner, model: const u8[:]) -> ToneTuner {
    var out = st;
    cpy64(out.model, model);
    out
}

fn settings(st: const ToneTuner&) -> ToneSettings { st.settings }
fn value(st: const ToneTuner&) -> const u8[:] { st.editor.value }
fn status(st: const ToneTuner&) -> ToneStatus { st.status }

fn cancel_pending(st: ToneTuner&) {
    st.wait_pending = false;
    let tk, ok = gate_cancel(st.gate);
    if ok {
        st.last_event = ToneTunerEvent { kind: ToneTunerEventKind.Cancel, ticket: tk, .. };
    }
}

fn set_text(st: ToneTuner&, text: const u8[:]) {
    cancel_pending(st);
    kui::long_set_text(st.editor, text);
    cpy4096(st.source, text);
    cpy4096(st.rendered, text);
    st.revision += 1;
    st.status = ToneStatus.Original;
    st.error.resize(0);
    st.changes_count = 0;
    st.copied_state = 0;
}

fn stop(st: ToneTuner&) {
    cancel_pending(st);
    st.status = ToneStatus.Stopped;
}

fn rewrite(st: ToneTuner&) -> u64 {
    cancel_pending(st);
    let tk = gate_begin(st.gate);
    st.requested_revision = st.revision;
    cpy4096(st.requested_draft, st.editor.value);
    st.status = ToneStatus.Rewriting;
    st.error.resize(0);
    st.copied_state = 0;
    st.last_event = ToneTunerEvent {
        kind: ToneTunerEventKind.Rewrite,
        ticket: tk,
        settings: st.settings,
        ..
    };
    tk
}

fn set_settings(st: ToneTuner&, next: ToneSettings, now: f64) {
    let clamped = ToneSettings {
        formality: max(0, min(2, next.formality)),
        detail: max(0, min(2, next.detail)),
        voice: next.voice,
    };
    if clamped.formality == st.settings.formality
        && clamped.detail == st.settings.detail
        && clamped.voice == st.settings.voice {
        return;
    }
    st.settings = clamped;
    sync_slider_values(st);
    cancel_pending(st);
    st.wait_pending = true;
    st.wait_at = now;
    st.status = ToneStatus.Waiting;
    st.error.resize(0);
    st.copied_state = 0;
    st.last_event = ToneTunerEvent {
        kind: ToneTunerEventKind.Settings,
        settings: clamped,
        ..
    };
}

fn recompute_diff_count(st: ToneTuner&) {
    let runs = changed_words(st.source, st.editor.value);
    var cnt: i64 = 0;
    var i: i64 = 0;
    while i < runs.len {
        if runs[i].changed { cnt += 1; }
        i += 1;
    }
    st.changes_count = cnt;
}

fn finish(st: ToneTuner&, ticket: u64, text: const u8[:]) -> bool {
    if !can_apply(
        st.gate.has_active,
        st.gate.active,
        ticket,
        st.requested_revision,
        st.revision,
        st.requested_draft,
        st.editor.value,
    ) {
        return false;
    }
    let _ = gate_settle(st.gate, ticket);
    kui::long_set_text(st.editor, text);
    cpy4096(st.rendered, text);
    recompute_diff_count(st);
    st.status = if st.changes_count == 0 { ToneStatus.Original } else { ToneStatus.Rewritten };
    st.error.resize(0);
    st.last_event = ToneTunerEvent { kind: ToneTunerEventKind.Rewritten, ticket: ticket, .. };
    true
}

fn fail(st: ToneTuner&, ticket: u64, err_msg: const u8[:]) -> bool {
    if !gate_settle(st.gate, ticket) { return false; }
    st.status = ToneStatus.Error;
    cpy160(st.error, err_msg);
    true
}

fn recipient_avatar(ui: kui_ui::Ui&, name: const u8[:], p: kui::Paint) -> kui_ui::El {
    let palette: u32[4] = [0x8468ab, 0x328b85, 0xbb7856, 0x5b78ab];
    var sum: i64 = 0;
    var i: i64 = 0;
    while i < name.len { sum += name[i]; i += 1; }
    let col = kui_ui::rgb(palette[sum % 4]);
    var ch: u8[..8] = [];
    if name.len > 0 {
        let cp, nxt = kui_ui::utf8_next(name, 0);
        if cp >= 'a' && cp <= 'z' { ch.push((cp - 32) as u8); }
        else {
            var k: i64 = 0;
            while k < min(nxt, 8) { ch.push(name[k]); k += 1; }
        }
    }
    kui_ui::div(ui)
        .size(36.0)
        .flex_none()
        .rounded_full()
        .bg(p.panel.blend(col.opacity(0.24)))
        .border_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, ch).text_size(14.0).font_medium().text_color(p.ink))
}

fn match_model_brand(model: const u8[:]) -> kui::BrandMark, bool {
    var lower: u8[..64] = [];
    var i: i64 = 0;
    while i < model.len && lower.len < 64 {
        let b = model[i];
        if b >= 'A' && b <= 'Z' { lower.push(b + 32); } else { lower.push(b); }
        i += 1;
    }
    if lower == "claude" || (lower.len >= 7 && lower[0..7] == "claude ") { return kui::BrandMark.Claude, true; }
    if lower == "openai" || (lower.len >= 4 && (lower[0..4] == "gpt-" || lower[0..4] == "gpt ")) { return kui::BrandMark.OpenAi, true; }
    if lower == "gemini" || (lower.len >= 7 && lower[0..7] == "gemini ") { return kui::BrandMark.Gemini, true; }
    return kui::BrandMark.Kense, false;
}

fn render_diff_preview(ui: kui_ui::Ui&, original: const u8[:], edited: const u8[:], ed_id: u64, h_px: f32, p: kui::Paint) -> kui_ui::El {
    let runs = changed_words(original, edited);
    let tint = p.success.opacity(0.19);
    var box = kui_ui::div(ui)
        .id_u64(ed_id)
        .role(kgpui::Role.MultilineTextInput)
        .tab_index(0)
        .w_full()
        .min_h(h_px)
        .max_h(h_px)
        .overflow_y_scroll()
        .cursor_text()
        .flex_col()
        .gap(0.0);

    var row = kui_ui::div(ui).w_full().min_h(25.6).flex_row().flex_wrap().items_center().gap(0.0);
    var i: i64 = 0;
    while i < runs.len {
        let r = runs[i];
        let seg = edited[r.start..(r.start + r.len)];
        if seg == "\n" {
            box = box.child(row);
            row = kui_ui::div(ui).w_full().min_h(25.6).flex_row().flex_wrap().items_center().gap(0.0);
        } else if seg.len > 0 {
            if r.changed {
                row = row.child(
                    kui_ui::div(ui).rounded(3.0).bg(tint).child(
                        kui_ui::text_el(ui, seg).text_size(16.0).line_height(25.6).text_color(p.ink)
                    )
                );
            } else {
                row = row.child(kui_ui::text_el(ui, seg).text_size(16.0).line_height(25.6).text_color(p.ink));
            }
        }
        i += 1;
    }
    box.child(row)
}

fn render(st: ToneTuner&, ui: kui_ui::Ui&) -> kui_ui::El {
    if !st.sliders_ready { init_sliders(st); }
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let now = kui_ui::now_secs();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let compact = ui.viewport_w < 552.0;
    let inset: f32 = if compact { 16.0 } else { 24.0 };

    let chg_id = kui_ui::eid_hash("tone-changes");
    let copy_id = kui_ui::eid_hash("tone-copy");
    let stop_id = kui_ui::eid_hash("tone-stop");
    let retry_id = kui_ui::eid_hash("tone-retry");
    let voice_base = kui_ui::eid_hash("tone-voice");

    st.last_event = ToneTunerEvent {};

    // 220ms debounce before emitting Rewrite
    if st.wait_pending {
        if now - st.wait_at >= 0.22 || rm {
            let _ = rewrite(st);
        } else {
            ui.request_animation_frame();
        }
    }

    // Handle editable draft input
    let ed_ev = kui::long_edit_input(st.editor, ui);
    if ed_ev == kui::EditEvent.Changed && st.editor.value != st.rendered {
        cpy4096(st.rendered, st.editor.value);
        cpy4096(st.source, st.editor.value);
        st.revision += 1;
        cancel_pending(st);
        st.status = ToneStatus.Original;
        st.changes_count = 0;
        st.copied_state = 0;
        st.last_event = ToneTunerEvent { kind: ToneTunerEventKind.Changed, .. };
    }

    // Handle voice chips
    let voices: VoiceTone[3] = [VoiceTone.Friendly, VoiceTone.Confident, VoiceTone.Empathetic];
    var vi: i64 = 0;
    while vi < 3 {
        let vid = kui_ui::eid_index(voice_base, vi);
        if ui.was_clicked(vid) {
            var next = st.settings;
            let v = voices[vi];
            if next.voice == v {
                next.voice = VoiceTone.Neutral;
            } else {
                next.voice = v;
                if v == VoiceTone.Friendly { next.formality = 0; next.detail = 1; }
                else if v == VoiceTone.Confident { next.formality = 2; next.detail = 0; }
                else if v == VoiceTone.Empathetic { next.formality = 1; next.detail = 2; }
            }
            set_settings(st, next, now);
            ui.request_animation_frame();
        }
        vi += 1;
    }

    // Handle footer button clicks
    if ui.was_clicked(chg_id) {
        st.show_changes = !st.show_changes;
        st.changes_motion.duration(if st.show_changes { 1.0 } else { 0.0 }, 0.18, rm);
    }
    if ui.was_clicked(copy_id) && !st.copying {
        st.copying = true;
        let ok = kui::clipboard_write(ui, st.editor.value);
        st.copying = false;
        st.copied_state = if ok { 1 } else { -1 };
        st.last_event = ToneTunerEvent { kind: ToneTunerEventKind.CopyResult, copy_ok: ok, .. };
    }
    if (st.status == ToneStatus.Waiting || st.status == ToneStatus.Rewriting) && ui.was_clicked(stop_id) {
        stop(st);
    }
    if (st.status == ToneStatus.Error || st.status == ToneStatus.Stopped) && ui.was_clicked(retry_id) {
        let _ = rewrite(st);
    }

    // Persistent Formality & Detail sliders
    let sl_w: f32 = min(592.0, max(200.0, ui.viewport_w - inset * 2.0 - 32.0));
    st.sl_formality.label = kui::tr(ui, "Formality", "正式程度");
    st.sl_formality.width = sl_w;
    let el_form, ch_form = kui_slider::render(st.sl_formality, ui, []);
    if ch_form {
        var next = st.settings;
        next.formality = min(2, max(0, round(st.sl_formality.value.low) as i64));
        set_settings(st, next, now);
        ui.request_animation_frame();
    }

    st.sl_detail.label = kui::tr(ui, "Detail", "详细程度");
    st.sl_detail.width = sl_w;
    let el_det, ch_det = kui_slider::render(st.sl_detail, ui, []);
    if ch_det {
        var next = st.settings;
        next.detail = min(2, max(0, round(st.sl_detail.value.low) as i64));
        set_settings(st, next, now);
        ui.request_animation_frame();
    }

    let sw_val, sw_moving = st.changes_motion.value(rm);
    if sw_moving { ui.request_animation_frame(); }
    let switches = kui_ui::clamp01(sw_val);

    let words = count_words(st.editor.value);
    let status_lbl = match st.status {
        Original => kui::tr(ui, "Original draft", "原始草稿"),
        Waiting => kui::tr(ui, "Rewriting…", "正在调整…"),
        Rewriting => kui::tr(ui, "Rewriting…", "正在调整…"),
        Rewritten => kui::tr(ui, "Rewritten", "已调整"),
        Stopped => kui::tr(ui, "Stopped", "已停止"),
        Error => kui::tr(ui, "Could not rewrite", "调整失败"),
    };

    // Header (min_h 64, py 8, hides stats when compact < 552)
    var hdr_left = kui_ui::div(ui).flex_row().items_center().gap(10.0).flex_1().min_w(0.0);
    if st.has_recipient {
        hdr_left = hdr_left
            .child(recipient_avatar(ui, st.recipient_name, p))
            .child(
                kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(2.0)
                    .child(kui_ui::text_el(ui, st.recipient_name).text_size(14.0).font_medium().text_color(p.ink).truncate())
                    .child(kui_ui::text_el(ui, st.recipient_subject).text_size(12.0).text_color(p.secondary).truncate())
            );
    } else {
        hdr_left = hdr_left.child(kui_ui::text_el(ui, st.label).text_size(14.0).font_medium().text_color(p.ink).truncate());
    }

    var header = kui_ui::div(ui)
        .w_full()
        .min_h(64.0)
        .py_pad(8.0)
        .px_pad(inset)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(hdr_left);

    if !compact {
        header = header.child(
            kui_ui::text_el(ui, str(st.changes_count, " ", kui::tr(ui, "changed", "处修改"), " · ", words, " ", kui::tr(ui, "words", "词")))
                .text_size(12.0)
                .text_color(p.secondary)
                .whitespace_nowrap()
        );
    }

    // Editable draft area (h 260 compact / 240 desktop, pt 20, pb 24, 16px lh 25.6)
    let ed_h: f32 = if compact { 260.0 } else { 240.0 };
    let ed_focused = ui.is_focused(st.editor.id);
    let draft_inner = if st.show_changes && st.changes_count > 0 && !ed_focused {
        render_diff_preview(ui, st.source, st.editor.value, st.editor.id, ed_h, p)
    } else {
        kui::long_input_multi(
            ui,
            st.editor,
            st.label,
            16.0,
            25.6,
            ed_h,
            ed_h,
            p.ink,
            p.faint,
            p.bright.opacity(0.18),
        )
    };
    let draft_box = kui_ui::div(ui)
        .w_full()
        .pt(20.0)
        .px_pad(inset)
        .pb(24.0)
        .child(draft_inner);

    // Voice preset chips (h 36, flex_1 when compact, hover bg(p.tray))
    var chips = kui_ui::div(ui).w_full().flex_row().flex_wrap().items_center().gap(8.0);
    vi = 0;
    while vi < 3 {
        let v = voices[vi];
        let v_lbl = if vi == 0 { kui::tr(ui, "Friendly", "友好") }
            else if vi == 1 { kui::tr(ui, "Confident", "自信") }
            else { kui::tr(ui, "Empathetic", "共情") };
        let sel = st.settings.voice == v;
        let vid = kui_ui::eid_index(voice_base, vi);
        chips = chips.child(
            kui_ui::div(ui)
                .id_u64(vid)
                .role(kgpui::Role.Button)
                .aria_label(v_lbl)
                .selected(sel)
                .tab_index(0)
                .h(36.0)
                .px_pad(12.0)
                .when(compact) { it.flex_1().min_w(0.0) }
                .when(!compact) { it.flex_none() }
                .rounded(8.0)
                .bg(if sel { p.bright.opacity(0.12) } else { kgpui::transparent_black() })
                .border_1()
                .border_color(if sel { p.line.blend(p.bright.opacity(0.45)) } else { p.line })
                .when(!sel) { it.hover_bg(p.tray) }
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, v_lbl).text_size(13.0).font_medium().text_color(if sel { p.ink } else { p.secondary }).whitespace_nowrap())
        );
        vi += 1;
    }

    let controls_sec = kui_ui::div(ui)
        .w_full()
        .pt(14.0)
        .px_pad(inset)
        .pb(12.0)
        .border_t_1()
        .border_color(p.line)
        .flex_col()
        .gap(14.0)
        .child(chips)
        .child(
            kui_ui::div(ui).w_full().flex_col().gap(4.0)
                .child(el_form)
                .child(
                    kui_ui::div(ui).w_full().flex_row().items_center().justify_between()
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Casual", "随和")).text_size(11.5).text_color(p.secondary))
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Neutral", "中性")).text_size(11.5).text_color(p.secondary))
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Formal", "正式")).text_size(11.5).text_color(p.secondary))
                )
        )
        .child(
            kui_ui::div(ui).w_full().flex_col().gap(4.0)
                .child(el_det)
                .child(
                    kui_ui::div(ui).w_full().flex_row().items_center().justify_between()
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Concise", "简洁")).text_size(11.5).text_color(p.secondary))
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Balanced", "均衡")).text_size(11.5).text_color(p.secondary))
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Detailed", "详尽")).text_size(11.5).text_color(p.secondary))
                )
        );

    // Footer actions (Changes switch 42x24 no border, 18px knob at left 3 + 18*t top 3)
    let copy_lbl = if st.copied_state == 1 { kui::tr(ui, "Copied", "已复制") }
        else if st.copied_state == -1 { kui::tr(ui, "Copy failed — retry", "复制失败，重试") }
        else { kui::tr(ui, "Copy", "复制") };

    var left_acts = kui_ui::div(ui)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .id_u64(chg_id)
                .role(kgpui::Role.Switch)
                .aria_label(kui::tr(ui, "Changes", "显示修改"))
                .selected(st.show_changes)
                .tab_index(0)
                .h(32.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_none()
                .child(
                    kui_ui::div(ui)
                        .w(42.0)
                        .h(24.0)
                        .rounded(12.0)
                        .relative()
                        .bg(p.stage.blend(p.bright.opacity(switches)))
                        .child(
                            kui_ui::div(ui)
                                .absolute()
                                .left(3.0 + 18.0 * switches)
                                .top(3.0)
                                .size(18.0)
                                .rounded(9.0)
                                .bg(p.panel.blend(p.inverse.opacity(switches)))
                        )
                )
                .child(kui_ui::text_el(ui, kui::tr(ui, "Changes", "显示修改")).text_size(12.5).text_color(p.ink).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui)
                .id_u64(copy_id)
                .role(kgpui::Role.Button)
                .aria_label(copy_lbl)
                .tab_index(0)
                .h(32.0)
                .px_pad(10.0)
                .rounded(8.0)
                .bg(p.panel)
                .hover_bg(p.hover)
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_none()
                .child(kui_ui::text_el(ui, copy_lbl).text_size(13.0).font_medium().text_color(p.ink).whitespace_nowrap())
        );

    if st.status == ToneStatus.Waiting || st.status == ToneStatus.Rewriting {
        let stop_lbl = kui::tr(ui, "Stop", "停止");
        left_acts = left_acts.child(
            kui_ui::div(ui)
                .id_u64(stop_id)
                .role(kgpui::Role.Button)
                .aria_label(stop_lbl)
                .tab_index(0)
                .h(32.0)
                .px_pad(10.0)
                .rounded(8.0)
                .bg(p.panel)
                .hover_bg(p.hover)
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_none()
                .child(kui_ui::text_el(ui, stop_lbl).text_size(13.0).font_medium().text_color(p.ink).whitespace_nowrap())
        );
    } else if st.status == ToneStatus.Error || st.status == ToneStatus.Stopped {
        let retry_lbl = kui::tr(ui, "Retry", "重试");
        left_acts = left_acts.child(
            kui_ui::div(ui)
                .id_u64(retry_id)
                .role(kgpui::Role.Button)
                .aria_label(retry_lbl)
                .tab_index(0)
                .h(28.0)
                .px_pad(10.0)
                .rounded(8.0)
                .bg(p.panel)
                .hover_bg(p.hover)
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_none()
                .child(kui_ui::text_el(ui, retry_lbl).text_size(13.0).font_medium().text_color(p.ink).whitespace_nowrap())
        );
    }

    var status_right = kui_ui::div(ui)
        .id("tone-status")
        .role(kgpui::Role.Status)
        .flex_row()
        .items_center()
        .gap(6.0)
        .flex_none();
    if st.model.len > 0 {
        let bm, has_bm = match_model_brand(st.model);
        if has_bm { status_right = status_right.child(kui::brand_mark_el(ui, bm, 13.0, p.secondary)); }
        status_right = status_right.child(kui_ui::text_el(ui, str(st.model, " · ", status_lbl)).text_size(12.0).text_color(p.secondary).whitespace_nowrap());
    } else {
        status_right = status_right.child(kui_ui::text_el(ui, status_lbl).text_size(12.0).text_color(p.secondary).whitespace_nowrap());
    }

    let footer = kui_ui::div(ui)
        .w_full()
        .min_h(56.0)
        .py_pad(12.0)
        .px_pad(inset)
        .border_t_1()
        .border_color(p.line)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(left_acts)
        .child(status_right);

    var card = kui_ui::div(ui)
        .id("tone-tuner")
        .role(kgpui::Role.Group)
        .w_full()
        .max_w(640.0)
        .rounded(rad)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .child(header)
        .child(draft_box);

    if st.status == ToneStatus.Error && st.error.len > 0 {
        card = card.child(
            kui_ui::div(ui).id("tone-error").role(kgpui::Role.Alert).px_pad(inset).pb(10.0).child(
                kui_ui::text_el(ui, st.error).text_size(12.0).text_color(p.danger)
            )
        );
    }

    card.child(controls_sec).child(footer)
}

var preview_states: ToneTuner[24] = [ToneTuner {}; 24];

fn demo_compose_reply(ui: const kui_ui::Ui&, s: ToneSettings) -> u8[..4096] {
    let greet = if s.formality == 2 { kui::tr(ui, "Dear Sofia,", "Sofia，您好：") }
        else if s.voice == VoiceTone.Friendly { kui::tr(ui, "Hi Sofia!", "Sofia，你好！") }
        else if s.voice == VoiceTone.Empathetic { kui::tr(ui, "Hi Sofia, I'm sorry for the duplicate charge.", "Sofia，你好。很抱歉给你带来了重复扣款的困扰。") }
        else { kui::tr(ui, "Hi Sofia,", "Sofia，你好。") };
    let body = if s.detail == 0 {
        kui::tr(
            ui,
            "We found a duplicate charge of $1,240 on invoice INV-20481. We have issued a refund to your original payment method.",
            "我们查到发票 INV-20481 上重复扣了 1,240 美元，已原路退款。",
        )
    } else {
        kui::tr(
            ui,
            "We found a duplicate charge of $1,240 on invoice INV-20481. We have issued a refund to your original payment method. It may take 5–10 business days to appear.\n\nPlease reply if you need anything else.\n\nBest,\nJordan",
            "我们查到发票 INV-20481 上重复扣了 1,240 美元，已原路退款。款项预计在 5–10 个工作日内到账。\n\n如需其他帮助，请直接回复。\n\nJordan",
        )
    };
    let extra = if s.detail == 2 {
        kui::tr(ui, "\n\nYou do not need to take any further action.", "\n\n你无需执行其他操作。")
    } else { "" };
    var out: u8[..4096] = [];
    let full = str(greet, "\n\n", body, extra);
    cpy4096(out, full);
    out
}

fn build_demo_tuner(ui: const kui_ui::Ui&, is_zh: bool) -> ToneTuner {
    let initial_text = demo_compose_reply(ui, ToneSettings { formality: 1, detail: 1, voice: VoiceTone.Neutral });
    var st = new(kui::tr(ui, "Reply", "回复"), initial_text)
        .with_recipient("Sofia Ramirez", kui::tr(ui, "Re: Duplicate charge on INV-20481", "回复：发票 INV-20481 重复扣款"))
        .with_model("Claude Sonnet 5.5");
    st.demo_zh = is_zh;
    st
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let g_demo .= preview_states[ui.preview_slot];
    let now = kui_ui::now_secs();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;

    if kui_ui::begin_demo(ui, "demo:tone_tuner:session") || g_demo.demo_zh != is_zh {
        g_demo = build_demo_tuner(ui, is_zh);
    }

    // Resolve simulated 850ms host rewrite
    if g_demo.demo_rewrite_tk > 0 {
        if now - g_demo.demo_rewrite_at >= 0.85 || rm {
            let tk = g_demo.demo_rewrite_tk;
            g_demo.demo_rewrite_tk = 0;
            let rewritten = demo_compose_reply(ui, g_demo.demo_rewrite_settings);
            let _ = finish(g_demo, tk, rewritten);
        } else {
            ui.request_animation_frame();
        }
    }

    let card = render(g_demo, ui);
    if g_demo.last_event.kind == ToneTunerEventKind.Rewrite {
        g_demo.demo_rewrite_tk = g_demo.last_event.ticket;
        g_demo.demo_rewrite_at = now;
        g_demo.demo_rewrite_settings = g_demo.last_event.settings;
        ui.request_animation_frame();
    } else if g_demo.last_event.kind == ToneTunerEventKind.Cancel {
        g_demo.demo_rewrite_tk = 0;
    }

    let p = kui::paint_get();
    let rad = kui::surface_radius();
    kui_ui::div(ui)
        .w_full()
        .p(if ui.viewport_w < 540.0 { 8.0 } else { 16.0 })
        .bg(p.stage)
        .rounded(rad)
        .flex_col()
        .items_center()
        .gap(10.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Simulated rewrite — text is not sent", "模拟改写，文字不会发送"))
                .text_size(12.0)
                .text_color(p.secondary)
        )
        .child(card)
}
