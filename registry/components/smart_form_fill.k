// SmartFormFill — Host-driven extraction into real editable Input & Textarea fields with conflict protection, review, and undo.
// Source-to-source pure-K port of KUI `registry/src/components/smart_form_fill.rs` & `extra_story/inputs.rs`.

namespace kui_smart_form_fill;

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
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;
import primitives.field;
import primitives.editor;
import components.input;
import components.textarea;

enum SmartFillStatus {
    Idle,
    Reading,
    Ready,
    Stopped,
    Failed,
    Submitted,
}

enum SmartFillEvent {
    None,
    Requested,
    Cancelled,
    Submitted,
}

struct SmartField {
    id: u8[..48] = [],
    label: u8[..64] = [],
    initial: u8[..256] = [],
}

struct SmartSuggestion {
    field: u8[..48] = [],
    value: u8[..256] = [],
    confidence: f32 = 1.0,
    source: u8[..128] = [],
    reason: u8[..128] = [],
}

fn cpy48(dst: u8[..48]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 48); if n > 0 { dst.append(src[0..n]); } }
fn cpy64(dst: u8[..64]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 64); if n > 0 { dst.append(src[0..n]); } }
fn cpy128(dst: u8[..128]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 128); if n > 0 { dst.append(src[0..n]); } }
fn cpy256(dst: u8[..256]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 256); if n > 0 { dst.append(src[0..n]); } }
fn cpy1024(dst: u8[..1024]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 1024); if n > 0 { dst.append(src[0..n]); } }

fn field_new(id: const u8[:], label: const u8[:]) -> SmartField {
    var f = SmartField {};
    cpy48(f.id, id);
    cpy64(f.label, label);
    f
}

fn with_value(f: SmartField, v: const u8[:]) -> SmartField {
    var out = f;
    cpy256(out.initial, v);
    out
}

fn suggestion_new(field: const u8[:], value: const u8[:], confidence: f32) -> SmartSuggestion {
    var s = SmartSuggestion {};
    cpy48(s.field, field);
    cpy256(s.value, value);
    s.confidence = if is_finite(confidence) { kui_ui::clamp01(confidence) } else { 0.0 };
    s
}

fn with_source(s: SmartSuggestion, src: const u8[:]) -> SmartSuggestion {
    var out = s;
    cpy128(out.source, src);
    out
}

fn with_reason(s: SmartSuggestion, reason: const u8[:]) -> SmartSuggestion {
    var out = s;
    cpy128(out.reason, reason);
    out
}

fn set_text_if_changed(f: kui::Field&, text: const u8[:]) {
    if f.value() != text {
        f.set_value(text);
    }
}

fn find_substr(haystack: const u8[:], needle: const u8[:]) -> i64 {
    if needle.len == 0 || needle.len > haystack.len { return -1; }
    let lim = haystack.len - needle.len;
    var i: i64 = 0;
    while i <= lim {
        if haystack[i..i + needle.len] == needle { return i; }
        i += 1;
    }
    -1
}

struct FieldState {
    spec: SmartField = SmartField {},
    input: kui_input::Input = kui_input::Input {},
    desc_buf: u8[..128] = [],
    err_buf: u8[..64] = [],
    revision: u64 = 0,
    start_revision: u64 = 0,
    before: u8[..256] = [],
    filled: u8[..256] = [],
    has_filled: bool = false,
    pending: SmartSuggestion = SmartSuggestion {},
    has_pending: bool = false,
    confidence: f32 = 0.0,
    has_confidence: bool = false,
    source: u8[..128] = [],
    needs_review: bool = false,
    composing: bool = false,
    flash: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

struct SmartFormFill {
    id_str: const u8[:] = "smart-form-fill",
    source: kui_textarea::Textarea = kui_textarea::Textarea {},
    source_err_buf: u8[..64] = [],
    source_composing: bool = false,
    fields: FieldState[..8] = [],
    threshold: f32 = 0.8,
    status: SmartFillStatus = SmartFillStatus.Idle,
    error: u8[..256] = [],
    request: u64 = 0,
    request_seq: u64 = 0,
    request_source: u8[..1024] = [],
    highlight: u8[..128] = [],
    has_highlight: bool = false,
    wide: bool = false,
    measured_w: f32 = 0.0,
    last_event: SmartFillEvent = SmartFillEvent.None,
    last_cancelled: u64 = 0,
}

fn new(specs: const SmartField[:], zh: bool = false) -> SmartFormFill {
    var form = SmartFormFill {
        id_str: "smart-form-fill",
        source: kui_textarea::new("smart-source", if zh { "来源文本" } else { "Source text" }),
        source_err_buf: [],
        source_composing: false,
        fields: [],
        threshold: 0.8,
        status: SmartFillStatus.Idle,
        error: [],
        request: 0,
        request_seq: 0,
        request_source: [],
        highlight: [],
        has_highlight: false,
        wide: false,
        measured_w: 0.0,
        last_event: SmartFillEvent.None,
        last_cancelled: 0,
    };
    var i: i64 = 0;
    while i < specs.len && form.fields.len < 8 {
        let sp = specs[i];
        var dup = false;
        var j: i64 = 0;
        while j < form.fields.len {
            if form.fields[j].spec.id == sp.id { dup = true; break; }
            j += 1;
        }
        if !dup {
            var inp = kui_input::new("", "");
            inp.field.id = kui_ui::eid_hash(sp.id);
            if sp.initial.len > 0 { inp.set_value(sp.initial); }
            var fs = FieldState {
                spec: sp,
                input: inp,
                desc_buf: [],
                err_buf: [],
                revision: 0,
                start_revision: 0,
                before: [],
                filled: [],
                has_filled: false,
                pending: SmartSuggestion {},
                has_pending: false,
                confidence: 0.0,
                has_confidence: false,
                source: [],
                needs_review: false,
                composing: false,
                flash: kui_ui::phase_clock_new(),
            };
            form.fields.push(fs);
        }
        i += 1;
    }
    form
}

fn with_id(s: SmartFormFill, id: const u8[:]) -> SmartFormFill {
    SmartFormFill { id_str: id, ..s }
}

fn with_review_threshold(s: SmartFormFill, thr: f32) -> SmartFormFill {
    if is_finite(thr) {
        return SmartFormFill { threshold: kui_ui::clamp01(thr), ..s };
    }
    s
}

fn status(s: const SmartFormFill&) -> SmartFillStatus { s.status }
fn active_request(s: const SmartFormFill&) -> u64 { s.request }
fn has_active_request(s: const SmartFormFill&) -> bool { s.request != 0 }
fn source_value(s: const SmartFormFill&) -> const u8[:] { s.source.value() }

fn find_field(s: const SmartFormFill&, id: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < s.fields.len {
        if s.fields[i].spec.id == id { return i; }
        i += 1;
    }
    -1
}

fn field_value(s: const SmartFormFill&, id: const u8[:]) -> const u8[:] {
    let idx = find_field(s, id);
    if idx < 0 { return ""; }
    s.fields[idx].input.value()
}

fn cancel_req(s: SmartFormFill&) {
    if s.request != 0 {
        s.last_cancelled = s.request;
        s.last_event = SmartFillEvent.Cancelled;
        s.request = 0;
    }
}

fn source_matches_request(s: const SmartFormFill&) -> bool {
    !s.source_composing && s.source.value() == s.request_source
}

fn invalidate_source(s: SmartFormFill&) {
    let was_running = s.request != 0;
    cancel_req(s);
    s.request_source.resize(0);
    s.status = if was_running { SmartFillStatus.Stopped } else { SmartFillStatus.Idle };
    s.error.resize(0);
    var i: i64 = 0;
    while i < s.fields.len {
        s.fields[i].has_pending = false;
        s.fields[i].needs_review = false;
        s.fields[i].has_confidence = false;
        s.fields[i].source.resize(0);
        s.fields[i].err_buf.resize(0);
        s.fields[i].desc_buf.resize(0);
        s.fields[i].input.set_error("");
        s.fields[i].input.set_description("");
        i += 1;
    }
    s.has_highlight = false;
    s.highlight.resize(0);
}

fn set_source_value(s: SmartFormFill&, text: const u8[:]) {
    set_text_if_changed(s.source.field, text);
    if s.request_source.len > 0 && s.source.value() != s.request_source {
        invalidate_source(s);
    }
}

fn set_source_composing(s: SmartFormFill&, composing: bool, text: const u8[:]) {
    s.source_composing = composing;
    if text.len > 0 || !composing {
        set_text_if_changed(s.source.field, text);
    }
}

fn on_field_manual_edit(s: SmartFormFill&, idx: i64, zh: bool) {
    if idx < 0 || idx >= s.fields.len { return; }
    s.fields[idx].revision += 1;
    s.fields[idx].has_filled = false;
    s.fields[idx].filled.resize(0);
    s.fields[idx].needs_review = s.fields[idx].has_pending;
    s.fields[idx].has_confidence = false;
    let prev_src = s.fields[idx].source;
    s.fields[idx].source.resize(0);
    let edited = if zh { "已编辑" } else { "Edited" };
    let rev_err = if s.fields[idx].needs_review {
        if zh { "请核对建议值" } else { "Review suggested value" }
    } else {
        ""
    };
    cpy64(s.fields[idx].err_buf, rev_err);
    cpy128(s.fields[idx].desc_buf, edited);
    s.fields[idx].input.set_error(s.fields[idx].err_buf);
    s.fields[idx].input.set_description(s.fields[idx].desc_buf);
    if prev_src.len > 0 && s.has_highlight && s.highlight == prev_src {
        s.has_highlight = false;
        s.highlight.resize(0);
    }
}

fn set_field_value(s: SmartFormFill&, id: const u8[:], text: const u8[:], zh: bool = false) {
    let idx = find_field(s, id);
    if idx < 0 { return; }
    if s.fields[idx].input.value() != text {
        s.fields[idx].input.set_value(text);
        on_field_manual_edit(s, idx, zh);
    }
}

fn set_field_composing(s: SmartFormFill&, id: const u8[:], composing: bool, text: const u8[:]) {
    let idx = find_field(s, id);
    if idx < 0 { return; }
    s.fields[idx].composing = composing;
    if text.len > 0 || !composing {
        set_text_if_changed(s.fields[idx].input.field, text);
    }
}

fn start(s: SmartFormFill&, zh: bool = false) -> bool {
    if s.source_composing { return false; }
    let txt = s.source.value();
    if trim(txt).len == 0 {
        cpy64(s.source_err_buf, if zh { "请先输入来源文本" } else { "Enter source text first" });
        s.source.set_error(s.source_err_buf);
        return false;
    }
    s.source_err_buf.resize(0);
    s.source.set_error("");
    cancel_req(s);
    s.request_seq += 1;
    if s.request_seq == 0 { s.request_seq = 1; }
    s.request = s.request_seq;
    cpy1024(s.request_source, txt);
    var i: i64 = 0;
    while i < s.fields.len {
        cpy256(s.fields[i].before, s.fields[i].input.value());
        s.fields[i].start_revision = s.fields[i].revision;
        s.fields[i].has_pending = false;
        i += 1;
    }
    s.error.resize(0);
    s.status = SmartFillStatus.Reading;
    s.last_event = SmartFillEvent.Requested;
    true
}

fn stop(s: SmartFormFill&) {
    if s.request != 0 {
        cancel_req(s);
        s.status = SmartFillStatus.Stopped;
    }
}

fn write_suggestion(s: SmartFormFill&, idx: i64, sug: SmartSuggestion, zh: bool, rm: bool) {
    let conf = if is_finite(sug.confidence) { kui_ui::clamp01(sug.confidence) } else { 0.0 };
    cpy256(s.fields[idx].filled, sug.value);
    s.fields[idx].has_filled = true;
    cpy128(s.fields[idx].source, sug.source);
    s.fields[idx].confidence = conf;
    s.fields[idx].has_confidence = true;
    s.fields[idx].has_pending = false;
    s.fields[idx].needs_review = conf < s.threshold;
    s.fields[idx].flash.restart(rm || kui::disabled_motion());

    let pct = round(conf * 100.0) as i64;
    var desc: u8[..128] = [];
    if sug.reason.len == 0 {
        format(desc, if zh { "可信度" } else { "Confidence" }, " ", pct, "%");
    } else {
        format(desc, if zh { "可信度" } else { "Confidence" }, " ", pct, "% · ", sug.reason);
    }
    s.fields[idx].desc_buf = desc;
    let rev_err = if s.fields[idx].needs_review {
        if zh { "请核对该值" } else { "Review this value" }
    } else {
        ""
    };
    cpy64(s.fields[idx].err_buf, rev_err);
    set_text_if_changed(s.fields[idx].input.field, sug.value);
    s.fields[idx].input.set_description(s.fields[idx].desc_buf);
    s.fields[idx].input.set_error(s.fields[idx].err_buf);
    if s.fields[idx].source.len > 0 {
        cpy128(s.highlight, s.fields[idx].source);
        s.has_highlight = true;
    } else {
        s.has_highlight = false;
        s.highlight.resize(0);
    }
}

fn apply(s: SmartFormFill&, request: u64, sug: SmartSuggestion, field_focused: bool = false, zh: bool = false, rm: bool = false) -> bool {
    if request == 0 || s.request != request { return false; }
    if !source_matches_request(s) {
        invalidate_source(s);
        return false;
    }
    let idx = find_field(s, sug.field);
    if idx < 0 { return false; }
    let cur_val = s.fields[idx].input.value();
    let changed_untracked = cur_val != s.fields[idx].before && (!s.fields[idx].has_filled || s.fields[idx].filled != cur_val);
    if s.fields[idx].composing || field_focused || s.fields[idx].revision != s.fields[idx].start_revision || changed_untracked {
        s.fields[idx].pending = sug;
        s.fields[idx].has_pending = true;
        s.fields[idx].needs_review = true;
        cpy64(s.fields[idx].err_buf, if zh { "请核对建议值" } else { "Review suggested value" });
        s.fields[idx].input.set_error(s.fields[idx].err_buf);
    } else {
        write_suggestion(s, idx, sug, zh, rm);
    }
    true
}

fn finish(s: SmartFormFill&, request: u64) -> bool {
    if request == 0 || s.request != request { return false; }
    if !source_matches_request(s) {
        invalidate_source(s);
        return false;
    }
    s.request = 0;
    s.status = SmartFillStatus.Ready;
    true
}

fn fail(s: SmartFormFill&, request: u64, msg: const u8[:]) -> bool {
    if request == 0 || s.request != request { return false; }
    if !source_matches_request(s) {
        invalidate_source(s);
        return false;
    }
    s.request = 0;
    cpy256(s.error, msg);
    s.status = SmartFillStatus.Failed;
    true
}

fn review(s: SmartFormFill&, id: const u8[:], accept_suggestion: bool, zh: bool = false, rm: bool = false) -> bool {
    if s.request_source.len > 0 && !source_matches_request(s) {
        invalidate_source(s);
        return false;
    }
    let idx = find_field(s, id);
    if idx < 0 || s.fields[idx].composing { return false; }
    if accept_suggestion && s.fields[idx].has_pending {
        let sug = s.fields[idx].pending;
        s.fields[idx].has_pending = false;
        write_suggestion(s, idx, sug, zh, rm);
    }
    s.fields[idx].has_pending = false;
    s.fields[idx].needs_review = false;
    s.fields[idx].err_buf.resize(0);
    s.fields[idx].input.set_error("");
    true
}

fn undo(s: SmartFormFill&) {
    stop(s);
    var i: i64 = 0;
    while i < s.fields.len {
        if !s.fields[i].composing {
            if s.fields[i].has_filled && s.fields[i].filled == s.fields[i].input.value() {
                set_text_if_changed(s.fields[i].input.field, s.fields[i].before);
                s.fields[i].err_buf.resize(0);
                s.fields[i].desc_buf.resize(0);
                s.fields[i].input.set_error("");
                s.fields[i].input.set_description("");
            }
            s.fields[i].has_filled = false;
            s.fields[i].filled.resize(0);
            s.fields[i].has_pending = false;
            s.fields[i].needs_review = false;
            s.fields[i].has_confidence = false;
            s.fields[i].source.resize(0);
        }
        i += 1;
    }
    s.has_highlight = false;
    s.highlight.resize(0);
    s.status = SmartFillStatus.Idle;
}

fn submit(s: SmartFormFill&, ui: kui_ui::Ui&) -> bool {
    if s.source_composing { return false; }
    if s.request_source.len > 0 && !source_matches_request(s) {
        invalidate_source(s);
        return false;
    }
    if s.request != 0 { return false; }
    var i: i64 = 0;
    while i < s.fields.len {
        if s.fields[i].needs_review || s.fields[i].has_pending {
            ui.set_focus(kui_ui::eid_child(s.fields[i].input.field.id, "editor"), true);
            return false;
        }
        i += 1;
    }
    var j: i64 = 0;
    while j < s.fields.len {
        if s.fields[j].composing { return false; }
        j += 1;
    }
    s.status = SmartFillStatus.Submitted;
    s.last_event = SmartFillEvent.Submitted;
    true
}

fn highlight_field(s: SmartFormFill&, idx: i64, active: bool) {
    if active && idx >= 0 && idx < s.fields.len && s.fields[idx].source.len > 0 {
        cpy128(s.highlight, s.fields[idx].source);
        s.has_highlight = true;
    } else {
        s.has_highlight = false;
        s.highlight.resize(0);
    }
}

fn render(s: SmartFormFill&, ui: kui_ui::Ui&) -> kui_ui::El, SmartFillEvent {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;

    s.last_event = SmartFillEvent.None;

    let base = kui_ui::eid_hash(s.id_str);
    let stop_id = kui_ui::eid_child(base, "stop");
    let run_id = kui_ui::eid_child(base, "run");
    let undo_id = kui_ui::eid_child(base, "undo");
    let save_id = kui_ui::eid_child(base, "save");

    // Measure card width for exact >= 424.0 breakpoint
    let card_b = ui.bounds_of(base);
    if card_b.size.width > 1.0 && abs(card_b.size.width - s.measured_w) > 0.5 {
        s.measured_w = card_b.size.width;
        ui.request_animation_frame();
    }
    let avail_w = if s.measured_w > 1.0 { s.measured_w } else { min(522.0, max(1.0, ui.viewport_w - 32.0)) };
    s.wide = avail_w >= 424.0;
    let inner_w = max(120.0, avail_w - 40.0);
    let field_w = if s.wide { max(100.0, (inner_w - 12.0) * 0.5) } else { inner_w };

    // Handle footer button clicks
    if s.request != 0 {
        if ui.was_clicked(stop_id) { stop(s); }
    } else {
        if ui.was_clicked(run_id) { let _ = start(s, zh); }
    }
    if ui.was_clicked(undo_id) { undo(s); }
    if ui.was_clicked(save_id) { let _ = submit(s, ui); }

    // Handle per-field review actions
    var ri: i64 = 0;
    while ri < s.fields.len {
        let keep_id = kui_ui::eid_index(kui_ui::eid_child(base, "keep"), ri);
        let rev_id = kui_ui::eid_index(kui_ui::eid_child(base, "review"), ri);
        if ui.was_clicked(keep_id) { let _ = review(s, s.fields[ri].spec.id, false, zh, rm); }
        if ui.was_clicked(rev_id) { let _ = review(s, s.fields[ri].spec.id, true, zh, rm); }
        ri += 1;
    }

    // Mount real Textarea for source text
    s.source.field.label = if zh { "来源文本" } else { "Source text" };
    let src_el, src_ev = s.source.field.render_control(ui, inner_w);
    if src_ev == kui::FieldEvent.Changed && s.request_source.len > 0 && s.source.value() != s.request_source {
        invalidate_source(s);
    }

    // Build source highlight preview strip when hovering/focusing a field whose source matches
    var src_wrap = kui_ui::div(ui).w_full().flex_col().gap(6.0).child(src_el);
    if s.has_highlight && s.highlight.len > 0 && find_substr(s.source.value(), s.highlight) >= 0 {
        src_wrap = src_wrap.child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(kui_ui::text_el(ui, if zh { "匹配片段：" } else { "Matched span:" }).text_size(11.5).text_color(p.faint))
                .child(
                    kui_ui::div(ui)
                        .px_pad(6.0)
                        .py_pad(2.0)
                        .rounded(4.0)
                        .bg(p.focus.opacity(0.24))
                        .child(kui_ui::text_el(ui, s.highlight).text_size(12.0).text_color(p.ink).truncate()),
                ),
        );
    }

    // Render real Input fields in 1-col (<424) or 2-col (>=424) grid with gap(12)
    var field_els: i32[..8] = [];
    var hovered_or_focused: i64 = -1;
    var fi: i64 = 0;
    while fi < s.fields.len {
        let fid_box = kui_ui::eid_index(kui_ui::eid_child(base, "field"), fi);
        let ed_id = kui_ui::eid_child(s.fields[fi].input.field.id, "editor");
        let is_foc = ui.is_focused(ed_id);
        let is_hov = ui.is_hovered(fid_box) || ui.bounds_of(fid_box).contains(ui.mouse_pos);
        if is_foc || is_hov { hovered_or_focused = fi; }

        s.fields[fi].input.field.label = s.fields[fi].spec.label;
        let inp_el, inp_ev = s.fields[fi].input.field.render_control(ui, field_w);
        s.fields[fi].input.field.label = "";
        if inp_ev == kui::FieldEvent.Changed {
            on_field_manual_edit(s, fi, zh);
        }

        let age, fl_act = s.fields[fi].flash.time(0.9, rm);
        if fl_act { ui.request_animation_frame(); }
        let tint: f32 = if !rm && age < 0.9 { (1.0 - kui_ui::ease(age / 0.9)) * 0.14 } else { 0.0 };

        var cell = kui_ui::div(ui)
            .id_u64(fid_box)
            .flex_1()
            .min_w_0()
            .rounded(rad)
            .bg(p.focus.opacity(tint))
            .flex_col()
            .gap(4.0)
            .child(inp_el);

        if s.fields[fi].needs_review {
            if s.fields[fi].has_pending {
                var sug_lbl: u8[>..] = [];
                format(sug_lbl, if zh { "建议值" } else { "Suggested" }, ": ", s.fields[fi].pending.value);
                cell = cell.child(kui_ui::text_el(ui, sug_lbl).text_size(12.0).text_color(p.secondary));
            }
            var rev_row = kui_ui::div(ui).flex_row().flex_wrap().items_center().gap(6.0);
            if s.fields[fi].has_pending {
                let keep_lbl = if zh { "保留当前值" } else { "Keep mine" };
                rev_row = rev_row.child(
                    kui::face(ui, "", keep_lbl, 32.0, rad, kui::Tone.Clear)
                        .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "keep"), fi))
                        .px_pad(8.0)
                        .hover_bg(p.hover)
                        .text(keep_lbl),
                );
            }
            let rev_lbl = if s.fields[fi].has_pending {
                if zh { "使用建议" } else { "Use suggestion" }
            } else {
                if zh { "确认无误" } else { "Mark checked" }
            };
            rev_row = rev_row.child(
                kui::face(ui, "", rev_lbl, 32.0, rad, kui::Tone.Clear)
                    .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "review"), fi))
                    .px_pad(8.0)
                    .hover_bg(p.hover)
                    .text(rev_lbl),
            );
            cell = cell.child(rev_row);
        }
        field_els.push(cell.idx);
        fi += 1;
    }

    if hovered_or_focused >= 0 {
        highlight_field(s, hovered_or_focused, true);
    }

    var grid = kui_ui::div(ui).w_full().min_w_0().flex_col().gap(12.0);
    if s.wide {
        var gi: i64 = 0;
        while gi < field_els.len {
            var r_el = kui_ui::div(ui).w_full().min_w_0().flex_row().items_start().gap(12.0)
                .child(kui_ui::El { idx: field_els[gi], ui: ui });
            if gi + 1 < field_els.len {
                r_el = r_el.child(kui_ui::El { idx: field_els[gi + 1], ui: ui });
            } else {
                r_el = r_el.child(kui_ui::div(ui).flex_1().min_w_0());
            }
            grid = grid.child(r_el);
            gi += 2;
        }
    } else {
        var gi: i64 = 0;
        while gi < field_els.len {
            grid = grid.child(kui_ui::El { idx: field_els[gi], ui: ui });
            gi += 1;
        }
    }

    let st_lbl: const u8[:] = match s.status {
        Idle => if zh { "准备就绪" } else { "Ready" },
        Reading => if zh { "正在读取" } else { "Reading" },
        Ready => if zh { "请核对结果" } else { "Review results" },
        Stopped => if zh { "已停止" } else { "Stopped" },
        Failed => if zh { "失败" } else { "Failed" },
        Submitted => if zh { "已提交" } else { "Submitted" },
    };

    var actions = kui_ui::div(ui).flex_row().flex_wrap().items_center().gap(8.0);
    if s.request != 0 {
        let lbl = if zh { "停止" } else { "Stop" };
        actions = actions.child(
            kui::face(ui, "", lbl, 36.0, rad, kui::Tone.Surface)
                .id_u64(stop_id)
                .px_pad(10.0)
                .border_1()
                .border_color(p.line)
                .hover_bg(p.hover)
                .text(lbl),
        );
    } else {
        let lbl = if s.status == SmartFillStatus.Failed || s.status == SmartFillStatus.Stopped {
            if zh { "重试" } else { "Try again" }
        } else {
            if zh { "从文本填写" } else { "Fill from text" }
        };
        actions = actions.child(
            kui::face(ui, "", lbl, 36.0, rad, kui::Tone.Surface)
                .id_u64(run_id)
                .px_pad(10.0)
                .border_1()
                .border_color(p.line)
                .hover_bg(p.hover)
                .text(lbl),
        );
    }
    let undo_lbl = if zh { "撤销" } else { "Undo" };
    let save_lbl = if zh { "保存" } else { "Save" };
    actions = actions
        .child(
            kui::face(ui, "", if zh { "撤销填写" } else { "Undo fill" }, 36.0, rad, kui::Tone.Clear)
                .id_u64(undo_id)
                .px_pad(10.0)
                .hover_bg(p.hover)
                .text(undo_lbl),
        )
        .child(
            kui::face(ui, "", save_lbl, 36.0, rad, kui::Tone.Primary)
                .id_u64(save_id)
                .px_pad(10.0)
                .text(save_lbl),
        );

    var card = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(if zh { "智能表单填写" } else { "Smart form fill" })
        .w_full()
        .max_w(522.0)
        .rounded(rad)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .p(20.0)
        .flex_col()
        .gap(16.0)
        .child(src_wrap)
        .child(grid);

    if s.status == SmartFillStatus.Failed && s.error.len > 0 {
        card = card.child(
            kui_ui::text_el(ui, s.error)
                .id_u64(kui_ui::eid_child(base, "error"))
                .role(kgpui::Role.Alert)
                .text_size(13.0)
                .text_color(p.danger),
        );
    }

    card = card.child(
        kui_ui::div(ui)
            .w_full()
            .flex_row()
            .flex_wrap()
            .justify_between()
            .items_center()
            .gap(12.0)
            .pt(16.0)
            .border_t_1()
            .border_color(p.line)
            .child(
                kui_ui::div(ui)
                    .min_h(36.0)
                    .flex_row()
                    .items_center()
                    .child(kui_ui::text_el(ui, st_lbl).text_size(12.0).line_height(18.0).text_color(p.secondary)),
            )
            .child(actions),
    );

    return card, s.last_event;
}

struct SmartDemoSlot {
    form: SmartFormFill = SmartFormFill {},
    fail_next: bool = false,
    submitted_note: bool = false,
    sim_req: u64 = 0,
    sim_start: f64 = 0.0,
    sim_applied: i64 = 0,
}

var demo_slots: SmartDemoSlot[>..] = [];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let _slot_idx = ui.preview_slot;
    while demo_slots.len <= _slot_idx { demo_slots.push(SmartDemoSlot {}); }
    let slot .= demo_slots[_slot_idx];

    if ui.begin_demo("demo:smart-form-fill", true) {
        let specs: SmartField[4] = if zh {
            [
                field_new("name", "姓名"),
                field_new("company", "公司"),
                field_new("email", "邮箱"),
                field_new("role", "职位"),
            ]
        } else {
            [
                field_new("name", "Full name"),
                field_new("company", "Company"),
                field_new("email", "Work email"),
                field_new("role", "Role"),
            ]
        };
        slot.form = with_id(new(specs, zh), "smart-form-fill");
        slot.form.set_source_value(if zh {
            "来自 Maya Okafor (maya@stripe.com)，Stripe 计费基础设施负责人，预计周四下午演示。"
        } else {
            "From Maya Okafor <maya@stripe.com> — Head of Billing Infrastructure at Stripe. Demo booked for Thursday afternoon."
        });
        slot.fail_next = false;
        slot.submitted_note = false;
        slot.sim_req = 0;
        slot.sim_applied = 0;
    }

    let fail_id = kui_ui::eid_hash("demo:smart-fail-toggle");
    if ui.was_clicked(fail_id) { slot.fail_next = !slot.fail_next; }

    // Drive simulated extraction (600ms initial + 140ms/field matching Rust story!)
    if slot.form.active_request() != 0 {
        let req = slot.form.active_request();
        if req != slot.sim_req {
            slot.sim_req = req;
            slot.sim_start = kui_ui::now_secs();
            slot.sim_applied = 0;
        }
        let elapsed = kui_ui::now_secs() - slot.sim_start;
        if elapsed < 0.60 {
            ui.request_animation_frame();
        } else if slot.fail_next {
            let _ = slot.form.fail(req, if zh { "提取服务暂时不可用，请重试。" } else { "Extraction service timed out. Try again." });
            slot.fail_next = false;
            slot.sim_req = 0;
        } else {
            let sugs: SmartSuggestion[4] = [
                with_source(suggestion_new("name", "Maya Okafor", 0.98), "Maya Okafor"),
                with_source(suggestion_new("company", "Stripe", 0.95), "Stripe"),
                with_source(suggestion_new("email", "maya@stripe.com", 0.99), "maya@stripe.com"),
                with_reason(
                    with_source(
                        suggestion_new("role", if zh { "计费基础设施负责人" } else { "Head of Billing Infrastructure" }, 0.64),
                        if zh { "计费基础设施负责人" } else { "Head of Billing Infrastructure" },
                    ),
                    if zh { "头衔可能需确认" } else { "Title inferred from signature" },
                ),
            ];
            let count_due = min(4, 1 + ((elapsed - 0.60) / 0.14) as i64);
            while slot.sim_applied < count_due {
                let idx = slot.sim_applied;
                let ed_id = kui_ui::eid_child(slot.form.fields[idx].input.field.id, "editor");
                let _ = slot.form.apply(req, sugs[idx], ui.is_focused(ed_id), zh, rm);
                slot.sim_applied += 1;
            }
            if slot.sim_applied >= 4 {
                let _ = slot.form.finish(req);
                slot.sim_req = 0;
            } else {
                ui.request_animation_frame();
            }
        }
    }

    let card, ev = slot.form.render(ui);
    if ev == SmartFillEvent.Submitted { slot.submitted_note = true; }

    let fail_lbl = if slot.fail_next {
        if zh { "下次请求将失败" } else { "Next request will fail" }
    } else {
        if zh { "模拟一次请求失败" } else { "Simulate a failed request" }
    };

    var root = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(10.0)
        .child(card)
        .child(
            kui_ui::div(ui)
                .id_u64(fail_id)
                .role(kgpui::Role.Button)
                .aria_label(fail_lbl)
                .tab_index(0)
                .h(28.0)
                .px_pad(10.0)
                .rounded(rad)
                .hover_bg(p.hover)
                .flex_row()
                .items_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, fail_lbl).text_size(12.0).text_color(if slot.fail_next { p.danger } else { p.secondary }).whitespace_nowrap()),
        );
    if slot.submitted_note {
        root = root.child(
            kui_ui::text_el(ui, if zh { "示例已提交；未保存任何数据" } else { "Example submitted; no data saved" })
                .text_size(12.0)
                .text_color(p.secondary),
        );
    }
    root
}
