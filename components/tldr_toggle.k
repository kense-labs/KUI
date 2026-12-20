// TldrToggle — Article views with host-provided, cancellable streamed summaries, caching, and source-paragraph jumping.
// Source-to-source pure-K port of KUI `registry/src/components/tldr_toggle.rs` & `extra_story/inputs.rs`.

namespace kui_tldr_toggle;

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
import primitives.glyph;
import primitives.brand_mark;

enum TldrMode {
    Full,
    Summary,
    KeyPoints,
}

enum TldrStatus {
    Idle,
    Thinking,
    Writing,
    Ready,
    Stopped,
    Failed,
}

enum TldrEvent {
    None,
    Requested,
    Cancelled,
    Jumped,
}

struct TldrParagraph {
    id: u8[..48] = [],
    text: u8[..512] = [],
}

struct TldrArticle {
    title: u8[..128] = [],
    source: u8[..64] = [],
    paragraphs: TldrParagraph[..24] = [],
}

struct TldrPoint {
    text: u8[..256] = [],
    source: u8[..48] = [],
}

struct TldrRequest {
    id: u64 = 0,
    mode: TldrMode = TldrMode.Summary,
    length: i32 = 1,
    target_words: i64 = 60,
    point_count: i64 = 4,
}

struct ResultData {
    text: u8[..1536] = [],
    points: TldrPoint[..12] = [],
}

fn copy_s48(dst: u8[..48]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(src.len, 48);
    if n > 0 { dst.append(src[0..n]); }
}

fn copy_s64(dst: u8[..64]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(src.len, 64);
    if n > 0 { dst.append(src[0..n]); }
}

fn copy_s128(dst: u8[..128]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(src.len, 128);
    if n > 0 { dst.append(src[0..n]); }
}

fn copy_s256(dst: u8[..256]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(src.len, 256);
    if n > 0 { dst.append(src[0..n]); }
}

fn copy_s512(dst: u8[..512]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(src.len, 512);
    if n > 0 { dst.append(src[0..n]); }
}

fn paragraph_new(id: const u8[:], text: const u8[:]) -> TldrParagraph {
    var p = TldrParagraph {};
    copy_s48(p.id, id);
    copy_s512(p.text, text);
    p
}

fn article_new(title: const u8[:], paras: const TldrParagraph[:]) -> TldrArticle {
    var a = TldrArticle {};
    copy_s128(a.title, title);
    let n = min(paras.len, 24);
    var i: i64 = 0;
    while i < n {
        a.paragraphs.push(paras[i]);
        i += 1;
    }
    a
}

fn with_source(a: TldrArticle, source: const u8[:]) -> TldrArticle {
    var out = a;
    copy_s64(out.source, source);
    out
}

fn point_new(text: const u8[:], source: const u8[:]) -> TldrPoint {
    var pt = TldrPoint {};
    copy_s256(pt.text, text);
    copy_s48(pt.source, source);
    pt
}

fn match_brand_mark(name: const u8[:]) -> kui::BrandMark, bool {
    if name.len >= 6 && name[0..6] == "Linear" { return kui::BrandMark.Linear, true; }
    if name.len >= 6 && name[0..6] == "Claude" { return kui::BrandMark.Claude, true; }
    if name.len >= 6 && name[0..6] == "Gemini" { return kui::BrandMark.Gemini, true; }
    if name.len >= 6 && name[0..6] == "OpenAI" { return kui::BrandMark.OpenAi, true; }
    if name.len >= 6 && name[0..6] == "Notion" { return kui::BrandMark.Notion, true; }
    if name.len >= 6 && name[0..6] == "Stripe" { return kui::BrandMark.Stripe, true; }
    if name.len >= 5 && name[0..5] == "Figma" { return kui::BrandMark.Figma, true; }
    if name.len >= 6 && name[0..6] == "GitHub" { return kui::BrandMark.GitHub, true; }
    return kui::BrandMark.Kense, false;
}

fn targets_for_length(len: i32) -> i64, i64 {
    let clamped = max(0, min(2, len));
    if clamped == 0 { return 35, 3; }
    if clamped == 1 { return 60, 4; }
    return 100, 6;
}

fn cache_slot_idx(mode: TldrMode, length: i32) -> i64 {
    let l = max(0, min(2, length)) as i64;
    if mode == TldrMode.Summary { return l; }
    if mode == TldrMode.KeyPoints { return 3 + l; }
    -1
}

struct TldrToggle {
    id_str: const u8[:] = "tldr-article",
    article: TldrArticle = TldrArticle {},
    model: u8[..64] = [],
    has_model: bool = false,
    mode: TldrMode = TldrMode.Full,
    length: i32 = 1,
    status: TldrStatus = TldrStatus.Idle,
    request_seq: u64 = 0,
    active: u64 = 0,
    result: ResultData = ResultData {},
    cache_valid: bool[6] = [false, false, false, false, false, false],
    cache_data: ResultData[6] = [ResultData {}; 6],
    error: u8[..256] = [],
    height_slide: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    measured_h: f32 = 0.0,
    crossfade: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    highlighted_id: u8[..48] = [],
    has_highlighted: bool = false,
    highlight_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    pending_jump_idx: i64 = -1,
    slider_dragging: bool = false,
    // Event output fields for host observation
    last_event: TldrEvent = TldrEvent.None,
    last_request: TldrRequest = TldrRequest {},
    last_cancelled: u64 = 0,
    last_jumped: u8[..48] = [],
}

fn new(article: TldrArticle) -> TldrToggle {
    TldrToggle {
        id_str: "tldr-article",
        article: article,
        model: [],
        has_model: false,
        mode: TldrMode.Full,
        length: 1,
        status: TldrStatus.Idle,
        request_seq: 0,
        active: 0,
        result: ResultData {},
        cache_valid: [false, false, false, false, false, false],
        cache_data: [ResultData {}; 6],
        error: [],
        height_slide: kui_ui::slide_snappy(1.0),
        measured_h: 0.0,
        crossfade: kui_ui::phase_clock_new(),
        highlighted_id: [],
        has_highlighted: false,
        highlight_clock: kui_ui::phase_clock_new(),
        pending_jump_idx: -1,
        slider_dragging: false,
        last_event: TldrEvent.None,
        last_request: TldrRequest {},
        last_cancelled: 0,
        last_jumped: [],
    }
}

fn with_id(s: TldrToggle, id: const u8[:]) -> TldrToggle {
    TldrToggle { id_str: id, ..s }
}

fn with_model(s: TldrToggle, model: const u8[:]) -> TldrToggle {
    var out = s;
    copy_s64(out.model, model);
    out.has_model = out.model.len > 0;
    out
}

fn mode(s: const TldrToggle&) -> TldrMode { s.mode }
fn status(s: const TldrToggle&) -> TldrStatus { s.status }
fn length(s: const TldrToggle&) -> i32 { s.length }
fn active_request(s: const TldrToggle&) -> u64 { s.active }
fn has_active_request(s: const TldrToggle&) -> bool { s.active != 0 }

fn cancel_active(s: TldrToggle&) {
    if s.active != 0 {
        s.last_cancelled = s.active;
        s.last_event = TldrEvent.Cancelled;
        s.active = 0;
    }
}

fn start_request(s: TldrToggle&) {
    cancel_active(s);
    s.result = ResultData {};
    s.error.resize(0);
    s.status = TldrStatus.Thinking;
    s.request_seq += 1;
    if s.request_seq == 0 { s.request_seq = 1; }
    let id = s.request_seq;
    s.active = id;
    let tw, pc = targets_for_length(s.length);
    s.last_request = TldrRequest {
        id: id,
        mode: s.mode,
        length: s.length,
        target_words: tw,
        point_count: pc,
    };
    s.last_event = TldrEvent.Requested;
}

fn select_mode(s: TldrToggle&, next_mode: TldrMode, rm: bool = false) {
    if s.mode == next_mode { return; }
    cancel_active(s);
    s.mode = next_mode;
    s.crossfade.restart(rm || kui::disabled_motion());
    s.has_highlighted = false;
    s.highlighted_id.resize(0);
    if next_mode == TldrMode.Full {
        s.status = TldrStatus.Idle;
    } else {
        let ci = cache_slot_idx(next_mode, s.length);
        if ci >= 0 && s.cache_valid[ci] {
            s.result = s.cache_data[ci];
            s.status = TldrStatus.Ready;
        } else {
            start_request(s);
        }
    }
}

fn set_length(s: TldrToggle&, len_in: i32, rm: bool = false) {
    let clamped = max(0, min(2, len_in));
    if s.length == clamped { return; }
    s.length = clamped;
    if s.mode != TldrMode.Full {
        cancel_active(s);
        let ci = cache_slot_idx(s.mode, clamped);
        if ci >= 0 && s.cache_valid[ci] {
            s.result = s.cache_data[ci];
            s.status = TldrStatus.Ready;
        } else {
            start_request(s);
        }
    }
}

fn append_text(s: TldrToggle&, request: u64, chunk: const u8[:]) -> bool {
    if request == 0 || s.active != request || s.mode != TldrMode.Summary {
        return false;
    }
    let room = 1536 - s.result.text.len;
    let n = min(room, chunk.len);
    if n > 0 { s.result.text.append(chunk[0..n]); }
    s.status = TldrStatus.Writing;
    true
}

fn append_point(s: TldrToggle&, request: u64, pt: TldrPoint) -> bool {
    if request == 0 || s.active != request || s.mode != TldrMode.KeyPoints {
        return false;
    }
    if s.result.points.len < 12 {
        s.result.points.push(pt);
    }
    s.status = TldrStatus.Writing;
    true
}

fn finish(s: TldrToggle&, request: u64) -> bool {
    if request == 0 || s.active != request { return false; }
    s.active = 0;
    s.status = TldrStatus.Ready;
    let ci = cache_slot_idx(s.mode, s.length);
    if ci >= 0 {
        s.cache_valid[ci] = true;
        s.cache_data[ci] = s.result;
    }
    true
}

fn fail(s: TldrToggle&, request: u64, msg: const u8[:]) -> bool {
    if request == 0 || s.active != request { return false; }
    s.active = 0;
    copy_s256(s.error, msg);
    s.status = TldrStatus.Failed;
    true
}

fn stop(s: TldrToggle&) {
    if s.active != 0 {
        cancel_active(s);
        s.status = TldrStatus.Stopped;
    }
}

fn retry(s: TldrToggle&) {
    if s.mode != TldrMode.Full {
        start_request(s);
    }
}

fn find_paragraph(s: const TldrToggle&, source: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < s.article.paragraphs.len {
        if s.article.paragraphs[i].id == source { return i; }
        i += 1;
    }
    -1
}

fn jump_to(s: TldrToggle&, source: const u8[:], rm: bool = false) -> bool {
    let idx = find_paragraph(s, source);
    if idx < 0 { return false; }
    cancel_active(s);
    s.mode = TldrMode.Full;
    s.status = TldrStatus.Idle;
    copy_s48(s.highlighted_id, s.article.paragraphs[idx].id);
    s.has_highlighted = true;
    s.highlight_clock.restart(rm || kui::disabled_motion());
    s.pending_jump_idx = idx;
    copy_s48(s.last_jumped, source);
    s.last_event = TldrEvent.Jumped;
    true
}

fn set_length_from_x(s: TldrToggle&, x: f32, b: kui_ui::Bounds, rm: bool) {
    if s.mode == TldrMode.Full || b.size.width <= 0.0 { return; }
    let t = kui_ui::clamp01((x - b.origin.x) / b.size.width);
    set_length(s, round(t * 2.0) as i32, rm);
}

fn render(s: TldrToggle&, ui: kui_ui::Ui&) -> kui_ui::El, TldrEvent {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;

    s.last_event = TldrEvent.None;

    let base = kui_ui::eid_hash(s.id_str);
    let m0_id = kui_ui::eid_child(base, "mode-0");
    let m1_id = kui_ui::eid_child(base, "mode-1");
    let m2_id = kui_ui::eid_child(base, "mode-2");
    let mode_ids: u64[3] = [m0_id, m1_id, m2_id];
    let len_id = kui_ui::eid_child(base, "length");
    let scroll_id = kui_ui::eid_child(base, "scroll");
    let body_inner_id = kui_ui::eid_child(base, "body-inner");
    let stop_id = kui_ui::eid_child(base, "stop");
    let retry_id = kui_ui::eid_child(base, "retry");

    // Handle mode clicks & arrow/home/end keyboard
    var mi: i64 = 0;
    while mi < 3 {
        let target_m = if mi == 0 { TldrMode.Full } else if mi == 1 { TldrMode.Summary } else { TldrMode.KeyPoints };
        if ui.was_clicked(mode_ids[mi]) {
            select_mode(s, target_m, rm);
        }
        if ui.is_focused(mode_ids[mi]) {
            var next_mi: i64 = -1;
            if ui.key_pressed_named("Left") { next_mi = (mi + 2) % 3; }
            else if ui.key_pressed_named("Right") { next_mi = (mi + 1) % 3; }
            else if ui.key_pressed_named("Home") { next_mi = 0; }
            else if ui.key_pressed_named("End") { next_mi = 2; }
            if next_mi >= 0 {
                let nm = if next_mi == 0 { TldrMode.Full } else if next_mi == 1 { TldrMode.Summary } else { TldrMode.KeyPoints };
                select_mode(s, nm, rm);
                ui.set_focus(mode_ids[next_mi], true);
            }
        }
        mi += 1;
    }

    // Handle length slider pointer + keyboard
    let disabled = s.mode == TldrMode.Full;
    let len_b = ui.bounds_of(len_id);
    if !disabled {
        var ei: i64 = 0;
        while ei < ui.events.len {
            let ev = ui.events[ei];
            let pt = kui_ui::point(ev.x, ev.y);
            if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 && len_b.contains(pt) {
                s.slider_dragging = true;
                ui.set_focus(len_id, false);
                set_length_from_x(s, ev.x, len_b, rm);
            } else if ev.kind == kui_ui::UiEventKind.MouseMove && s.slider_dragging {
                set_length_from_x(s, ev.x, len_b, rm);
            } else if ev.kind == kui_ui::UiEventKind.MouseUp && ev.button == 1 {
                s.slider_dragging = false;
            }
            ei += 1;
        }
        if ui.is_focused(len_id) {
            if ui.key_pressed_named("Left") || ui.key_pressed_named("Down") {
                set_length(s, max(0, s.length - 1), rm);
            } else if ui.key_pressed_named("Right") || ui.key_pressed_named("Up") {
                set_length(s, min(2, s.length + 1), rm);
            } else if ui.key_pressed_named("Home") {
                set_length(s, 0, rm);
            } else if ui.key_pressed_named("End") {
                set_length(s, 2, rm);
            }
        }
    } else {
        s.slider_dragging = false;
    }

    // Handle KeyPoint jumps
    if s.mode == TldrMode.KeyPoints {
        var pi: i64 = 0;
        while pi < s.result.points.len {
            let pid = kui_ui::eid_index(kui_ui::eid_child(base, "point"), pi);
            if ui.was_clicked(pid) {
                let src = s.result.points[pi].source;
                if find_paragraph(s, src) >= 0 {
                    let _ = jump_to(s, src, rm);
                    break;
                }
            }
            pi += 1;
        }
    }

    // Handle Stop & Retry
    if s.active != 0 && ui.was_clicked(stop_id) {
        stop(s);
    }
    if (s.status == TldrStatus.Stopped || s.status == TldrStatus.Failed) && ui.was_clicked(retry_id) {
        retry(s);
    }

    // Handle deferred focus + scroll-into-view after source jump
    if s.pending_jump_idx >= 0 && s.mode == TldrMode.Full && s.pending_jump_idx < s.article.paragraphs.len {
        let j_idx = s.pending_jump_idx;
        let para_id = kui_ui::eid_index(kui_ui::eid_child(base, "paragraph"), j_idx);
        ui.set_focus(para_id, true);
        let sb = ui.bounds_of(scroll_id);
        let pb = ui.bounds_of(para_id);
        if sb.size.height > 1.0 && pb.size.height > 1.0 {
            let sc .= ui.state_of(scroll_id);
            let rel_top = pb.origin.y - sb.origin.y + sc.scroll_y;
            let rel_bot = rel_top + pb.size.height;
            if rel_top < sc.scroll_y {
                sc.scroll_y = max(0.0, rel_top);
            } else if rel_bot > sc.scroll_y + sb.size.height {
                sc.scroll_y = max(0.0, rel_bot - sb.size.height);
            }
            s.pending_jump_idx = -1;
        } else {
            // Wait one frame for paragraph layout bounds then scroll into view
            ui.request_animation_frame();
        }
    }

    // Mode bar
    let m_labels: (const u8[:])[3] = [
        if zh { "全文" } else { "Full" },
        if zh { "摘要" } else { "Summary" },
        if zh { "要点" } else { "Key points" },
    ];
    var controls = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(base, "modes"))
        .role(kgpui::Role.Group)
        .aria_label(if zh { "阅读模式" } else { "Reading mode" })
        .flex_row()
        .items_center()
        .gap(2.0)
        .p(3.0)
        .rounded(rad)
        .bg(p.tray);

    var mj: i64 = 0;
    while mj < 3 {
        let sel = (mj == 0 && s.mode == TldrMode.Full)
            || (mj == 1 && s.mode == TldrMode.Summary)
            || (mj == 2 && s.mode == TldrMode.KeyPoints);
        var btn = kui::face(ui, "", m_labels[mj], 32.0, rad, kui::Tone.Clear)
            .id_u64(mode_ids[mj])
            .px_pad(12.0)
            .aria_toggled(if sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .text_color(if sel { p.ink } else { p.secondary })
            .text(m_labels[mj]);
        if sel {
            btn = btn.bg(p.panel).border_1().border_color(p.line);
        }
        controls = controls.child(btn);
        mj += 1;
    }

    // Length slider (opacity 0.45 on slider ONLY, not spoken label)
    let tw, pc = targets_for_length(s.length);
    var spoken: u8[>..] = [];
    if s.mode == TldrMode.KeyPoints {
        format(spoken, pc, " ", if zh { "个要点" } else { "points" });
    } else {
        format(spoken, "~", tw, " ", if zh { "字" } else { "words" });
    }
    let frac = (s.length as f32) * 0.5;
    let slider_el = kui_ui::div(ui)
        .id_u64(len_id)
        .relative()
        .w(120.0)
        .h(32.0)
        .flex_none()
        .flex_row()
        .items_center()
        .role(kgpui::Role.Slider)
        .aria_label(if zh { "摘要长度" } else { "Summary length" })
        .aria_value(spoken)
        .aria_numeric_value(s.length)
        .aria_min_numeric_value(0.0)
        .aria_max_numeric_value(2.0)
        .tab_index(if disabled { -1 } else { 0 })
        .focus_ring(p.focus)
        .opacity(if disabled { 0.45 } else { 1.0 })
        .cursor(if disabled { kgpui::CursorStyle.Arrow } else { kgpui::CursorStyle.PointingHand })
        .child(
            kui_ui::div(ui)
                .w_full()
                .h(4.0)
                .rounded_full()
                .bg(p.hover)
                .overflow_hidden()
                .child(kui_ui::div(ui).h_full().w_pct(frac).bg(p.bright)),
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(frac * 120.0 - 7.0)
                .top(9.0)
                .size(14.0)
                .rounded_full()
                .bg(p.panel)
                .border_1()
                .border_color(p.faint)
                .shadow_sm(),
        );

    let len_group = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(slider_el)
        .child(kui_ui::text_el(ui, spoken).text_size(12.0).text_color(p.secondary).whitespace_nowrap());

    // Content body
    let body_gap: f32 = match s.mode {
        Full => 4.0,
        Summary => 12.0,
        KeyPoints => 0.0,
    };
    var body = kui_ui::div(ui).id_u64(body_inner_id).flex_col().gap(body_gap).w_full().flex_none();

    if s.mode == TldrMode.Full {
        let hl_age, hl_act = s.highlight_clock.time(0.76, rm);
        if hl_act { ui.request_animation_frame(); }
        let hl_alpha: f32 = if !s.has_highlighted || rm || hl_age >= 0.76 {
            0.0
        } else if hl_age < 0.16 {
            kui_ui::ease(hl_age / 0.16)
        } else {
            1.0 - kui_ui::ease((hl_age - 0.16) / 0.60)
        };
        var i: i64 = 0;
        while i < s.article.paragraphs.len {
            let para = s.article.paragraphs[i];
            let marked = s.has_highlighted && s.highlighted_id == para.id;
            let pid = kui_ui::eid_index(kui_ui::eid_child(base, "paragraph"), i);
            body = body.child(
                kui_ui::div(ui)
                    .id_u64(pid)
                    .flex_none()
                    .w_full()
                    .tab_index(-1)
                    .focus_ring(p.focus)
                    .py_pad(4.0)
                    .px_pad(10.0)
                    .rounded(8.0)
                    .bg(p.focus.opacity(if marked { hl_alpha * 0.20 } else { 0.0 }))
                    .child(kui_ui::text_el(ui, para.text).w_full().text_size(14.0).line_height(22.0).text_color(p.ink)),
            );
            i += 1;
        }
    } else if s.mode == TldrMode.Summary {
        if s.result.text.len > 0 {
            body = body.child(
                kui_ui::text_el(ui, s.result.text)
                    .flex_none()
                    .w_full()
                    .text_size(14.0)
                    .line_height(22.0)
                    .text_color(p.ink),
            );
        }
    } else {
        var i: i64 = 0;
        while i < s.result.points.len {
            let pt = s.result.points[i];
            let valid = find_paragraph(s, pt.source) >= 0;
            let pid = kui_ui::eid_index(kui_ui::eid_child(base, "point"), i);
            var aria_lbl: u8[>..] = [];
            format(aria_lbl, if zh { "跳转到原文" } else { "Jump to source" }, ": ", pt.text);

            var row = kui_ui::div(ui)
                .id_u64(pid)
                .flex_none()
                .w_full()
                .pt(if i == 0 { 0.0 } else { 10.0 })
                .pb(if i + 1 == s.result.points.len { 0.0 } else { 10.0 })
                .flex_row()
                .items_start()
                .gap(12.0)
                .child(
                    kui_ui::div(ui)
                        .mt(3.0)
                        .size(16.0)
                        .flex_none()
                        .child(kui::glyph_icon(ui, kui::Glyph.Check, 16.0, p.secondary)),
                )
                .child(
                    kui_ui::text_el(ui, pt.text)
                        .flex_1()
                        .min_w_0()
                        .text_size(14.0)
                        .line_height(22.0)
                        .text_color(p.ink),
                );

            if valid {
                row = row
                    .cursor_pointer()
                    .role(kgpui::Role.Button)
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .aria_label(aria_lbl)
                    .child(
                        kui_ui::div(ui)
                            .flex_none()
                            .h(28.0)
                            .min_w(36.0)
                            .mt(-3.0)
                            .mr(-8.0)
                            .mb(-3.0)
                            .px_pad(8.0)
                            .rounded(rad)
                            .hover_bg(p.tray)
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .child(kui_ui::text_el(ui, str("§", i + 1)).text_size(12.0).text_color(p.secondary).whitespace_nowrap()),
                    );
            }
            body = body.child(row);
            i += 1;
        }
    }

    if s.mode != TldrMode.Full && s.status == TldrStatus.Thinking {
        body = body.child(
            kui_ui::text_el(ui, if zh { "正在思考…" } else { "Thinking…" })
                .flex_none()
                .text_size(14.0)
                .line_height(22.0)
                .text_color(p.secondary),
        );
    }
    if s.status == TldrStatus.Failed && s.error.len > 0 {
        body = body.child(
            kui_ui::text_el(ui, s.error)
                .id_u64(kui_ui::eid_child(base, "error"))
                .flex_none()
                .role(kgpui::Role.Alert)
                .text_size(13.0)
                .text_color(p.danger),
        );
    }

    // Animated scrollable viewport height (clamped 1..300) + crossfade
    let inner_b = ui.bounds_of(body_inner_id);
    if inner_b.size.height > 1.0 && abs(inner_b.size.height - s.measured_h) > 0.5 {
        s.measured_h = inner_b.size.height;
        ui.request_animation_frame();
    }
    let desired_h = if s.measured_h > 1.0 { kui_ui::clampf(s.measured_h, 1.0, 300.0) } else { 140.0 };
    if s.measured_h <= 1.0 {
        s.height_slide.reset(desired_h);
        ui.request_animation_frame();
    } else {
        s.height_slide.duration(desired_h, 0.26, rm);
    }
    let cur_h, h_act = s.height_slide.value(rm);
    let cf_t, cf_act = s.crossfade.time(0.16, rm);
    if h_act || cf_act { ui.request_animation_frame(); }
    let enter_op = kui_ui::ease(cf_t / 0.16);

    let content = kui_ui::div(ui)
        .relative()
        .w_full()
        .h(max(1.0, cur_h))
        .child(
            kui_ui::div(ui)
                .id_u64(scroll_id)
                .w_full()
                .h_full()
                .max_h(300.0)
                .overflow_y_scroll()
                .opacity(enter_op)
                .child(body),
        );

    // Footer: shows "{model} · {status}" ONLY when status is non-empty!
    let st_lbl: const u8[:] = match s.status {
        Idle => "",
        Thinking => if zh { "思考中" } else { "Thinking" },
        Writing => if zh { "生成中" } else { "Writing" },
        Ready => if zh { "已完成" } else { "Ready" },
        Stopped => if zh { "已停止" } else { "Stopped" },
        Failed => if zh { "失败" } else { "Failed" },
    };
    var foot_txt: u8[>..] = [];
    if st_lbl.len > 0 {
        if s.has_model {
            format(foot_txt, s.model, " · ", st_lbl);
        } else {
            foot_txt.append(st_lbl);
        }
    }

    var foot_left = kui_ui::div(ui).flex_row().items_center().gap(7.0);
    if s.has_model {
        let bm, has_bm = match_brand_mark(s.model);
        if has_bm { foot_left = foot_left.child(kui::brand_mark_el(ui, bm, 14.0, p.ink)); }
    }
    if foot_txt.len > 0 {
        foot_left = foot_left.child(kui_ui::text_el(ui, foot_txt).text_size(12.0).line_height(16.0).text_color(p.secondary));
    }

    var footer = kui_ui::div(ui)
        .w_full()
        .min_h(32.0)
        .mt(16.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(foot_left);

    if s.active != 0 {
        let lbl = if zh { "停止" } else { "Stop" };
        footer = footer.child(
            kui::face(ui, "", lbl, 32.0, rad, kui::Tone.Clear)
                .id_u64(stop_id)
                .px_pad(12.0)
                .hover_bg(p.hover)
                .text(lbl),
        );
    }
    if s.status == TldrStatus.Stopped || s.status == TldrStatus.Failed {
        let lbl = if zh { "重试" } else { "Try again" };
        footer = footer.child(
            kui::face(ui, "", lbl, 32.0, rad, kui::Tone.Clear)
                .id_u64(retry_id)
                .px_pad(12.0)
                .hover_bg(p.hover)
                .text(lbl),
        );
    }

    var card = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Article)
        .aria_label(s.article.title)
        .w_full()
        .max_w(680.0)
        .rounded(rad)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .p(24.0)
        .flex_col()
        .gap(8.0);

    if s.article.source.len > 0 {
        let sbm, has_sbm = match_brand_mark(s.article.source);
        var src_row = kui_ui::div(ui).flex_row().items_center().gap(6.0);
        if has_sbm { src_row = src_row.child(kui::brand_mark_el(ui, sbm, 14.0, p.ink)); }
        src_row = src_row.child(kui_ui::text_el(ui, s.article.source).text_size(12.0).text_color(p.secondary));
        card = card.child(src_row);
    }

    card = card
        .child(kui_ui::text_el(ui, s.article.title).text_size(18.0).line_height(24.0).font_medium().text_color(p.ink))
        .child(
            kui_ui::div(ui)
                .w_full()
                .mt(12.0)
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(24.0)
                .child(controls)
                .child(len_group),
        )
        .child(content)
        .child(footer);

    return card, s.last_event;
}

struct TldrDemoSlot {
    ctrl: TldrToggle = TldrToggle {},
    fail_next: bool = false,
    sim_req: u64 = 0,
    sim_start: f64 = 0.0,
    sim_emitted: i64 = 0,
}

var demo_slots: TldrDemoSlot[>..] = [];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let _slot_idx = ui.preview_slot;
    while demo_slots.len <= _slot_idx { demo_slots.push(TldrDemoSlot {}); }
    let slot .= demo_slots[_slot_idx];

    if ui.begin_demo("demo:tldr-toggle", true) {
        let paras: TldrParagraph[3] = if zh {
            [
                paragraph_new("sync-boot", "启动工作区同步现在分批读取最近 30 天的增量日志，而不是一次性拉取全量状态快照，使冷启动中位耗时下降 54%。"),
                paragraph_new("sync-cache", "本地 IndexedDB 索引改为按项目分区，后台只重放变更过的分区，大幅减少了低内存设备上的垃圾回收卡顿。"),
                paragraph_new("sync-retry", "遇到网络抖动时，离线写入队列会自动合并同一条记录的连续编辑，并在恢复连接后按因果顺序幂等提交。"),
            ]
        } else {
            [
                paragraph_new("sync-boot", "Workspace boot sync now streams the last 30 days of delta logs in batches instead of pulling a full snapshot, cutting median cold start time by 54%."),
                paragraph_new("sync-cache", "Local IndexedDB tables are now partitioned per project so background replay touches only dirty partitions, eliminating GC pauses on lower-memory laptops."),
                paragraph_new("sync-retry", "When connections drop, the offline mutation queue coalesces repeated edits to the same record and replays them idempotently in causal order upon reconnect."),
            ]
        };
        let art = with_source(article_new(if zh { "让工作区同步更快" } else { "Making workspace sync faster" }, paras), "Linear");
        slot.ctrl = with_model(with_id(new(art), "tldr-toggle"), "Claude Haiku 5.5");
        slot.fail_next = false;
        slot.sim_req = 0;
        slot.sim_emitted = 0;
    }

    let fail_id = kui_ui::eid_hash("demo:tldr-fail-toggle");
    if ui.was_clicked(fail_id) {
        slot.fail_next = !slot.fail_next;
    }

    // Drive simulated host streaming (700ms thinking + 180ms/chunk matching Rust story!)
    if slot.ctrl.active_request() != 0 {
        let req = slot.ctrl.active_request();
        if req != slot.sim_req {
            slot.sim_req = req;
            slot.sim_start = kui_ui::now_secs();
            slot.sim_emitted = 0;
        }
        let elapsed = kui_ui::now_secs() - slot.sim_start;
        if elapsed < 0.70 {
            ui.request_animation_frame();
        } else if slot.fail_next {
            let _ = slot.ctrl.fail(req, if zh { "连接超时，未能生成摘要。" } else { "Request timed out before a summary arrived." });
            slot.fail_next = false;
            slot.sim_req = 0;
        } else {
            let step_n = 1 + ((elapsed - 0.70) / 0.18) as i64;
            if slot.ctrl.mode() == TldrMode.Summary {
                let chunks: (const u8[:])[3] = if zh {
                    [
                        "工作区同步改为按增量日志分批加载，使冷启动耗时降低 54%。",
                        "本地索引按项目分区后，仅重放脏分区，显著减少卡顿。",
                        "弱网场景下，离线队列会合并连续编辑并幂等重放。",
                    ]
                } else {
                    [
                        "Workspace sync now streams batched 30-day delta logs, cutting cold start time by 54%. ",
                        "Project-partitioned local caches avoid full replay and eliminate GC pauses. ",
                        "Offline writes coalesce consecutive edits and replay idempotently on reconnect.",
                    ]
                };
                while slot.sim_emitted < min(3, step_n) {
                    let _ = slot.ctrl.append_text(req, chunks[slot.sim_emitted]);
                    slot.sim_emitted += 1;
                }
                if slot.sim_emitted >= 3 {
                    let _ = slot.ctrl.finish(req);
                    slot.sim_req = 0;
                } else {
                    ui.request_animation_frame();
                }
            } else if slot.ctrl.mode() == TldrMode.KeyPoints {
                let pts: TldrPoint[3] = if zh {
                    [
                        point_new("冷启动改为增量日志分批读取，中位耗时降低 54%。", "sync-boot"),
                        point_new("本地索引按项目分区，后台只重放变更分区。", "sync-cache"),
                        point_new("离线队列自动合并连续编辑并按因果顺序幂等提交。", "sync-retry"),
                    ]
                } else {
                    [
                        point_new("Batched 30-day delta logs cut cold start median latency by 54%.", "sync-boot"),
                        point_new("Per-project IndexedDB partitions eliminate GC stalls during background replay.", "sync-cache"),
                        point_new("Offline queue coalesces repeated edits and commits idempotently on reconnect.", "sync-retry"),
                    ]
                };
                while slot.sim_emitted < min(3, step_n) {
                    let _ = slot.ctrl.append_point(req, pts[slot.sim_emitted]);
                    slot.sim_emitted += 1;
                }
                if slot.sim_emitted >= 3 {
                    let _ = slot.ctrl.finish(req);
                    slot.sim_req = 0;
                } else {
                    ui.request_animation_frame();
                }
            }
        }
    }

    let card, _ = slot.ctrl.render(ui);

    let fail_lbl = if slot.fail_next {
        if zh { "下次请求将失败" } else { "Next request will fail" }
    } else {
        if zh { "模拟一次请求失败" } else { "Simulate a failed request" }
    };

    kui_ui::div(ui)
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
        )
}
