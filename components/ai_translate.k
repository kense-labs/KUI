// AiTranslate (MessageTranslation) — Stream a message translation in place and switch back to original text.
// Direct pure-K port of upstream KUI `registry/src/components/ai_translate.rs`
// and `apps/story/src/family_story/operations.rs` ("ai-translate").

namespace kui_ai_translate;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.brand_mark;
import primitives.portraits;
import primitives.flyout;
import primitives.ops_surface;

struct TranslationRequest {
    active: bool = false,
    ticket: i64 = 0,
    language: u8[..48] = [],
}

struct Reading {
    language: u8[..48] = [],
    text: u8[..512] = [],
    original: bool = true,
}

struct LangEntry {
    name: u8[..48] = [],
}

struct CacheEntry {
    language: u8[..48] = [],
    source: u8[..512] = [],
    text: u8[..512] = [],
}

struct MessageTranslation {
    id_str: const u8[:],
    author: u8[..64] = [],
    original: u8[..512] = [],
    detected: u8[..48] = [],
    credit: u8[..64] = [],
    byline: u8[..128] = [],
    portrait_idx: i64 = -1, // >= 0 uses collection_portrait
    languages: LangEntry[..12] = [],
    ticket: i64 = 0,
    reading: Reading = Reading {},
    before_request: Reading = Reading {},
    picker: bool = false,
    active_language: i64 = 0,
    cache: CacheEntry[..12] = [],
    has_request: bool = false,
    request_lang: u8[..48] = [],
    has_failed: bool = false,
    failed_lang: u8[..48] = [],
    has_prior: bool = false,
    prior_paragraph: u8[..512] = [],
    swap: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    message_height: kui_ui::Slide = kui_ui::Slide {},
    last_width: f32 = 0.0,
    pending_request: TranslationRequest = TranslationRequest {},
}

fn copy_48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(48, s.len);
    if n > 0 { dst.append(s[0..n]); }
}

fn copy_64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(64, s.len);
    if n > 0 { dst.append(s[0..n]); }
}

fn copy_128(dst: u8[..128]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(128, s.len);
    if n > 0 { dst.append(s[0..n]); }
}

fn copy_512(dst: u8[..512]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(512, s.len);
    if n > 0 { dst.append(s[0..n]); }
}

fn lower_ascii(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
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
    let lim = hay.len - needle.len + 1;
    var i: i64 = 0;
    while i < lim {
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

fn credit_brand_mark(credit: const u8[:]) -> kui::BrandMark, bool {
    if contains_ci(credit, "claude") { return kui::BrandMark.Claude, true; }
    if contains_ci(credit, "gpt") || contains_ci(credit, "openai") { return kui::BrandMark.OpenAi, true; }
    if contains_ci(credit, "gemini") { return kui::BrandMark.Gemini, true; }
    if contains_ci(credit, "mistral") { return kui::BrandMark.Mistral, true; }
    if contains_ci(credit, "deepseek") { return kui::BrandMark.DeepSeek, true; }
    return kui::BrandMark.Kense, false;
}

// Sentence boundary detector matching Rust `ai_translate.rs:230-246`:
// Does not split on decimal versions like "4.2", splits on '!', '?', '。', '！', '？',
// or '.' followed by whitespace or EOF.
fn sentence_starts(text: const u8[:]) -> i64[>..] {
    var starts: i64[>..] = [];
    var is_new = true;
    var off: i64 = 0;
    while off < text.len {
        let cp, nxt = kui_ui::utf8_next(text, off);
        let step = max(off + 1, nxt);
        let is_ws = cp == 32 || cp == 9 || cp == 10 || cp == 13 || cp == 0x3000;
        if is_new && !is_ws {
            starts.push(off);
            is_new = false;
        }
        var next_ws = true;
        if step < text.len {
            let ncp, _ = kui_ui::utf8_next(text, step);
            next_ws = ncp == 32 || ncp == 9 || ncp == 10 || ncp == 13 || ncp == 0x3000;
        }
        if cp == '!' || cp == '?' || cp == 0x3002 || cp == 0xFF01 || cp == 0xFF1F || (cp == '.' && next_ws) {
            is_new = true;
        }
        off = step;
    }
    starts
}

fn language_display_name(ui: const kui_ui::Ui&, name: const u8[:]) -> const u8[:] {
    if name == "English" { return kui::tr(ui, "English", "英语"); }
    if name == "Deutsch" { return kui::tr(ui, "German", "德语"); }
    if name == "Español" { return kui::tr(ui, "Spanish", "西班牙语"); }
    if name == "日本語" { return kui::tr(ui, "Japanese", "日语"); }
    if name == "Português" { return kui::tr(ui, "Portuguese", "葡萄牙语"); }
    if name == "Français" || name == "French" { return kui::tr(ui, "French", "法语"); }
    name
}

fn trigger_id(id: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id), "languages") }
fn menu_id(id: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id), "translation-menu") }
fn lang_item_id(id: const u8[:], idx: i64) -> u64 { kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "language"), idx) }
fn toggle_original_id(id: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id), "original") }
fn retry_id(id: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id), "retry") }

fn new(id: const u8[:], author: const u8[:], original: const u8[:], langs: const (const u8[:])[:]) -> MessageTranslation {
    var st = MessageTranslation {
        id_str: id,
        portrait_idx: -1,
        swap: kui_ui::phase_clock_new(),
        message_height: kui_ui::slide_new(0.0),
        ..
    };
    copy_64(st.author, author);
    copy_512(st.original, original);
    var i: i64 = 0;
    while i < langs.len && st.languages.len < 12 {
        var le = LangEntry {};
        copy_48(le.name, langs[i]);
        st.languages.push(le);
        i += 1;
    }
    st
}

fn with_byline(st: MessageTranslation, byline: const u8[:]) -> MessageTranslation {
    var out = st;
    copy_128(out.byline, byline);
    out
}

fn with_portrait(st: MessageTranslation, portrait_idx: i64) -> MessageTranslation {
    MessageTranslation { portrait_idx: portrait_idx, ..st }
}

fn selected_text(st: const MessageTranslation&) -> const u8[:] {
    if st.reading.original { return st.original; }
    st.reading.text
}

fn source_choice(st: const MessageTranslation&, choice: const u8[:]) -> bool {
    if st.detected.len == 0 { return false; }
    if eq_ci(choice, st.detected) { return true; }
    (st.detected == "French" || st.detected == "法语") && choice == "Français"
}

fn show_original(st: MessageTranslation&, rm: bool) {
    if !st.reading.original {
        copy_512(st.prior_paragraph, st.selected_text());
        st.has_prior = true;
        st.swap.restart(rm);
    }
    st.has_request = false;
    st.request_lang.resize(0);
    st.has_failed = false;
    st.failed_lang.resize(0);
    st.reading.original = true;
}

fn start_request(st: MessageTranslation&, language: const u8[:], rm: bool) {
    if st.has_request && st.request_lang == language { return; }
    st.ticket += 1;
    st.has_failed = false;
    st.failed_lang.resize(0);

    // Check cache first -> instant crossfade without re-streaming!
    var ci: i64 = 0;
    while ci < st.cache.len {
        if st.cache[ci].language == language && st.cache[ci].source == st.original {
            copy_512(st.prior_paragraph, st.selected_text());
            st.has_prior = true;
            st.swap.restart(rm);
            copy_48(st.reading.language, language);
            copy_512(st.reading.text, st.cache[ci].text);
            st.reading.original = false;
            st.has_request = false;
            st.request_lang.resize(0);
            return;
        }
        ci += 1;
    }

    if !st.has_request {
        st.before_request = st.reading;
    }
    st.reading = st.before_request;
    st.has_request = true;
    copy_48(st.request_lang, language);
    st.has_prior = false;
    st.prior_paragraph.resize(0);
    st.swap.restart(rm);
    st.reading.text.resize(0);

    st.pending_request = TranslationRequest { active: true, ticket: st.ticket, .. };
    copy_48(st.pending_request.language, language);
}

fn update_translation(
    st: MessageTranslation&,
    ticket: i64,
    ok: bool,
    text: const u8[:],
    finished: bool,
) {
    if ticket != st.ticket || !st.has_request { return; }
    if ok {
        copy_512(st.reading.text, text);
        if finished {
            let lang = st.request_lang;
            st.has_request = false;
            st.request_lang.resize(0);
            // Update or insert cache entry
            var found = false;
            var ci: i64 = 0;
            while ci < st.cache.len {
                if st.cache[ci].language == lang {
                    copy_512(st.cache[ci].source, st.original);
                    copy_512(st.cache[ci].text, st.reading.text);
                    found = true;
                    break;
                }
                ci += 1;
            }
            if !found && st.cache.len < 12 {
                var ce = CacheEntry {};
                copy_48(ce.language, lang);
                copy_512(ce.source, st.original);
                copy_512(ce.text, st.reading.text);
                st.cache.push(ce);
            }
            copy_48(st.reading.language, lang);
            st.reading.original = false;
        }
    } else {
        copy_48(st.failed_lang, st.request_lang);
        st.has_failed = true;
        st.has_request = false;
        st.request_lang.resize(0);
        st.reading = st.before_request;
    }
}

fn close_menu(st: MessageTranslation&, ui: kui_ui::Ui&, trig_id: u64, keyboard: bool) {
    st.picker = false;
    ui.set_focus(trig_id, keyboard);
    ui.request_animation_frame();
}

fn choose_lang(st: MessageTranslation&, ui: kui_ui::Ui&, idx: i64, trig_id: u64, rm: bool, keyboard: bool) {
    if idx < 0 || idx >= st.languages.len { return; }
    let lang = st.languages[idx].name;
    close_menu(st, ui, trig_id, keyboard);
    if st.source_choice(lang) {
        st.show_original(rm);
    } else {
        st.start_request(lang, rm);
    }
}

fn render_author_avatar(ui: kui_ui::Ui&, author: const u8[:], portrait_idx: i64, p: kui::Paint) -> kui_ui::El {
    if portrait_idx >= 0 {
        return kui::collection_portrait(ui, portrait_idx, 34.0);
    }
    var init_s: u8[..16] = [];
    var cnt: i64 = 0;
    var in_w = false;
    var off: i64 = 0;
    while off < author.len && cnt < 2 {
        let cp, nxt = kui_ui::utf8_next(author, off);
        let step = max(off + 1, nxt);
        if cp == 32 || cp == 9 { in_w = false; }
        else if !in_w {
            in_w = true;
            if init_s.len + (step - off) <= 16 { init_s.append(author[off..step]); cnt += 1; }
        }
        off = step;
    }
    kui_ui::div(ui)
        .size(34.0)
        .flex_none()
        .rounded_full()
        .bg(kui_ui::rgb(0x8a65ac).opacity(0.18))
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, init_s).text_size(11.0).text_color(p.ink))
}

fn render(st: MessageTranslation&, ui: kui_ui::Ui&) -> kui_ui::El, TranslationRequest {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let r_md = kui::theme_global().tokens.radius.md;
    let r_surf = kui::surface_radius();
    let base = kui_ui::eid_hash(st.id_str);
    let compact = ui.viewport_w < 500.0;
    let tight = ui.viewport_w < 408.0;
    let inset: f32 = if compact { 16.0 } else { 20.0 };

    let trig_id = trigger_id(st.id_str);
    let m_id = menu_id(st.id_str);
    let tog_id = toggle_original_id(st.id_str);
    let ret_id = retry_id(st.id_str);
    let msg_inner_id = kui_ui::eid_child(base, "msg-inner");
    let status_swap_id = kui_ui::eid_child(base, "translation-status");

    st.pending_request = TranslationRequest {};

    let was_picker = st.picker;
    let trig_b = ui.bounds_of(trig_id);
    let menu_b = ui.bounds_of(m_id);
    let has_bounds = (trig_b.size.width > 0.0 || trig_b.size.height > 0.0)
        || (menu_b.size.width > 0.0 || menu_b.size.height > 0.0);

    // Check menu item clicks first while open
    var clicked_lang: i64 = -1;
    if was_picker {
        var li: i64 = 0;
        while li < st.languages.len {
            if ui.was_clicked(lang_item_id(st.id_str, li)) {
                clicked_lang = li;
                break;
            }
            li += 1;
        }
    }

    if clicked_lang >= 0 {
        choose_lang(st, ui, clicked_lang, trig_id, rm, ui.click_from_keyboard);
    } else if ui.was_clicked(trig_id) {
        if was_picker {
            close_menu(st, ui, trig_id, ui.click_from_keyboard);
        } else {
            st.picker = true;
            st.active_language = 0;
            var li: i64 = 0;
            while li < st.languages.len {
                if st.languages[li].name == st.reading.language {
                    st.active_language = li;
                    break;
                }
                li += 1;
            }
            ui.set_focus(m_id, ui.click_from_keyboard);
            ui.request_animation_frame();
        }
    } else if was_picker {
        let outside_down = has_bounds && ui.mouse_down_outside2(trig_b, menu_b);
        if outside_down {
            close_menu(st, ui, trig_id, false);
        } else if ui.is_focused(m_id) || ui.is_focused(trig_id) {
            if ui.key_pressed_named("Escape") || ui.key_pressed_named("Tab") {
                close_menu(st, ui, trig_id, true);
            } else if ui.key_pressed_named("Up") {
                st.active_language = max(0, st.active_language - 1);
            } else if ui.key_pressed_named("Down") && st.languages.len > 0 {
                st.active_language = min(st.languages.len - 1, st.active_language + 1);
            } else if ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") {
                choose_lang(st, ui, st.active_language, trig_id, rm, true);
            }
        }
    }

    // Hover updates active_language inside open menu
    if st.picker && ui.has_mouse_move() {
        var hi: i64 = 0;
        while hi < st.languages.len {
            if ui.is_hovered(lang_item_id(st.id_str, hi)) {
                st.active_language = hi;
                break;
            }
            hi += 1;
        }
    }

    let loading_now = st.has_request;
    let has_result_now = if loading_now { st.before_request.language.len > 0 } else { st.reading.language.len > 0 };
    if ui.was_clicked(tog_id) && has_result_now && !loading_now {
        st.picker = false;
        if st.reading.original {
            st.start_request(st.reading.language, rm);
        } else {
            st.show_original(rm);
        }
    }
    if ui.was_clicked(ret_id) && st.has_failed {
        let target = st.failed_lang;
        st.has_failed = false;
        st.failed_lang.resize(0);
        st.start_request(target, rm);
    }

    let loading = st.has_request;
    let has_result = if loading { st.before_request.language.len > 0 } else { st.reading.language.len > 0 };
    let swap_dur: f32 = if loading { 0.20 } else { 0.16 };
    let age, swap_active = st.swap.time(swap_dur, rm);
    if swap_active { ui.request_animation_frame(); }

    // Build single-paragraph message body (inline remaining original sentences while streaming)
    var msg_inner = kui_ui::div(ui).id_u64(msg_inner_id).relative().w_full().flex_none();
    if loading {
        let prev_src: const u8[:] = if st.before_request.original { st.original } else { st.before_request.text };
        let next_s = st.reading.text;
        let next_starts = sentence_starts(next_s);
        let prev_starts = sentence_starts(prev_src);
        var combined: u8[>..] = [];
        combined.append(next_s);
        var has_rem = false;
        var rem_cut: i64 = prev_src.len;
        if next_starts.len < prev_starts.len {
            let cut = prev_starts[next_starts.len];
            if cut < prev_src.len {
                has_rem = true;
                rem_cut = cut;
            }
        }
        if !has_rem {
            msg_inner = msg_inner.child(
                kui_ui::text_el(ui, combined).text_size(15.0).line_height(24.0).text_color(p.ink)
            );
        } else {
            // Keep both halves flowing inline in one paragraph block (dimming remaining original)
            let dim = 1.0 - 0.55 * kui_ui::clamp01(age / 0.20);
            var inline_flow = kui_ui::div(ui).w_full().flex_row().flex_wrap().items_start();
            if combined.len > 0 {
                var head_txt: u8[>..] = [];
                head_txt.append(combined);
                head_txt.push(' ');
                inline_flow = inline_flow.child(
                    kui_ui::text_el(ui, head_txt).text_size(15.0).line_height(24.0).text_color(p.ink)
                );
            }
            let rem_part = prev_src[rem_cut..prev_src.len];
            inline_flow = inline_flow.child(
                kui_ui::text_el(ui, rem_part).text_size(15.0).line_height(24.0).text_color(p.ink.opacity(dim))
            );
            msg_inner = msg_inner.child(inline_flow);
        }
    } else {
        let in_op: f32 = if st.has_prior { kui_ui::clamp01(age / 0.16) } else { 1.0 };
        msg_inner = msg_inner.child(
            kui_ui::div(ui)
                .w_full()
                .opacity(in_op)
                .child(kui_ui::text_el(ui, st.selected_text()).text_size(15.0).line_height(24.0).text_color(p.ink))
        );
        if st.has_prior && age < 0.10 {
            msg_inner = msg_inner.child(
                kui_ui::div(ui)
                    .absolute()
                    .inset_0()
                    .overflow_hidden()
                    .opacity(kui_ui::clamp01(1.0 - age / 0.10))
                    .child(kui_ui::text_el(ui, st.prior_paragraph).text_size(15.0).line_height(24.0).text_color(p.ink))
            );
        } else if st.has_prior && age >= 0.16 {
            st.has_prior = false;
        }
    }

    // Smooth message height slide (0.24s, reset on width change)
    let mb = ui.bounds_of(msg_inner_id);
    if mb.size.height > 1.0 {
        if abs(mb.size.width - st.last_width) > 0.5 || st.message_height.to <= 0.0 {
            st.message_height.reset(mb.size.height);
            st.last_width = mb.size.width;
        } else {
            st.message_height.duration(mb.size.height, 0.24, rm);
        }
    }
    let cur_h, h_active = st.message_height.value(rm);
    if h_active { ui.request_animation_frame(); }

    var msg_wrap = kui_ui::div(ui).w_full().flex_col();
    if mb.size.height > 1.0 && cur_h > 1.0 && h_active {
        msg_wrap = msg_wrap.h(cur_h).overflow_hidden();
    }
    msg_wrap = msg_wrap.child(msg_inner);

    // Trigger & Show original/translation toggle
    let trigger_label: const u8[:] = if loading {
        st.request_lang
    } else if !st.reading.original && st.reading.language.len > 0 {
        st.reading.language
    } else {
        kui::tr(ui, "Translate", "翻译")
    };

    let trigger = kui::face(ui, "", kui::tr(ui, "Translate", "翻译"), 32.0, r_surf, kui::Tone.Clear)
        .id_u64(trig_id)
        .expanded(st.picker)
        .border_1()
        .border_color(p.line)
        .hover_bg(p.hover)
        .w(126.0)
        .px_pad(8.0)
        .gap(6.0)
        .child(kui::glyph_icon(ui, kui::Glyph.Globe, 14.0, p.secondary))
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .child(kui_ui::text_el(ui, trigger_label).text_size(13.0).font_medium().text_color(p.ink).truncate())
        )
        .child(kui::glyph_icon(ui, if st.picker { kui::Glyph.Up } else { kui::Glyph.Down }, 12.0, p.secondary));

    var controls = kui_ui::div(ui).flex_row().flex_wrap().items_center().gap(8.0).child(trigger);
    if has_result && !loading {
        let toggle_lbl = if st.reading.original {
            kui::tr(ui, "Show translation", "查看译文")
        } else {
            kui::tr(ui, "Show original", "查看原文")
        };
        controls = controls.child(
            kui::ops_text_action(ui, tog_id, toggle_lbl, false)
                .min_w(126.0)
                .border_1()
                .border_color(p.line)
        );
    }

    // Status row with swap_label
    var status_buf: u8[..128] = [];
    if loading {
        status_buf.append(kui::tr(ui, "Translating to", "正在翻译成"));
        status_buf.push(' ');
        status_buf.append(language_display_name(ui, st.request_lang));
    } else if st.has_failed {
        status_buf.append(kui::tr(ui, "Couldn't translate", "翻译失败"));
    } else if !st.reading.original && st.reading.language.len > 0 {
        status_buf.append(kui::tr(ui, "Translated from", "译自"));
        status_buf.push(' ');
        status_buf.append(language_display_name(ui, st.detected));
    } else if has_result {
        status_buf.append(kui::tr(ui, "Showing original", "正在查看原文"));
    } else {
        status_buf.append(st.credit);
    }

    var status_row = kui_ui::div(ui).flex_row().flex_wrap().items_center().gap(6.0);
    if !compact {
        status_row = status_row.justify_end().min_w(140.0);
    } else {
        status_row = status_row.w_full();
    }
    if st.has_failed {
        status_row = status_row.child(kui::glyph_icon(ui, kui::Glyph.Alert, 14.0, p.danger));
    } else {
        let bm, has_bm = credit_brand_mark(st.credit);
        if has_bm {
            status_row = status_row.child(kui::brand_mark_el(ui, bm, 16.0, p.ink));
        }
    }
    let status_ink = if st.has_failed { p.danger } else { p.secondary };
    status_row = status_row.child(kui::ops_swap_label(ui, status_swap_id, status_buf, 12.0, status_ink, 17.0));
    if st.has_failed {
        status_row = status_row.child(kui::ops_text_action(ui, ret_id, kui::tr(ui, "Retry", "重试"), false));
    }

    // Header row
    var head = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .gap(11.0)
        .child(render_author_avatar(ui, st.author, st.portrait_idx, p))
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .gap(0.0)
                .child(kui::ops_title(ui, st.author).truncate())
                .when(st.byline.len > 0) { it.child(kui::ops_note(ui, st.byline).truncate()) }
        );
    if st.detected.len > 0 {
        let det_name = language_display_name(ui, st.detected);
        var det_buf: u8[..64] = [];
        if !tight {
            det_buf.append(kui::tr(ui, "Detected", "检测到"));
            det_buf.push(' ');
        }
        det_buf.append(det_name);
        head = head.child(
            kui_ui::div(ui)
                .flex_none()
                .px_pad(8.0)
                .py_pad(2.0)
                .rounded(r_surf)
                .bg(p.panel)
                .border_1()
                .border_color(p.line)
                .child(kui_ui::text_el(ui, det_buf).text_size(11.0).text_color(p.ink).whitespace_nowrap())
        );
    }

    var footer = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(8.0)
        .child(controls);
    if !compact { footer = footer.child(kui_ui::div(ui).flex_1()); }
    footer = footer.child(status_row);

    var card = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(st.author)
        .relative()
        .w_full()
        .max_w(620.0)
        .p(inset)
        .flex_col()
        .gap(14.0)
        .rounded(r_md)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .child(head)
        .child(msg_wrap)
        .child(footer);

    // Floating `.overlay()` language menu anchored 5px below trigger
    if st.picker {
        let menu_w = min(218.0, max(1.0, ui.viewport_w - 24.0));
        let est_h: f32 = 34.0 + st.languages.len * 32.0;
        let anchor_pt, above = kui::place_anchor_box(trig_b, ui.viewport_w, ui.viewport_h, est_h, 5.0, 8.0);
        let card_b = ui.bounds_of(base);
        let ox = card_b.origin.x;
        let oy = card_b.origin.y;
        let px_x = min(max(8.0, anchor_pt.x), max(8.0, ui.viewport_w - 8.0 - menu_w));

        var menu = kui_ui::div(ui)
            .id_u64(m_id)
            .role(kgpui::Role.Menu)
            .aria_label(kui::tr(ui, "Translate to", "翻译成"))
            .tab_index(0)
            .absolute()
            .overlay()
            .left(px_x - ox)
            .w(menu_w)
            .p(4.0)
            .flex_col()
            .gap(0.0)
            .rounded(r_surf)
            .bg(p.panel)
            .border_1()
            .border_color(p.line)
            .shadow_lg()
            .child(
                kui_ui::div(ui)
                    .px_pad(8.0)
                    .py_pad(4.0)
                    .child(kui::ops_note(ui, kui::tr(ui, "Translate to", "翻译成")))
            );
        if above {
            menu = menu.top(max(8.0, anchor_pt.y - est_h) - oy);
        } else {
            menu = menu.top(min(anchor_pt.y, max(8.0, ui.viewport_h - 8.0 - est_h)) - oy);
        }

        var li: i64 = 0;
        while li < st.languages.len {
            let lname = st.languages[li].name;
            let is_orig = st.source_choice(lname);
            let is_sel = if st.reading.original { is_orig } else { st.reading.language == lname };
            let is_act = st.active_language == li;
            let sub_lbl = if is_orig { kui::tr(ui, "Original", "原文") } else { language_display_name(ui, lname) };

            var check_box = kui_ui::div(ui).size(14.0).flex_none().flex_row().items_center().justify_center();
            if is_sel {
                check_box = check_box.child(kui::glyph_icon(ui, kui::Glyph.Check, 14.0, p.ink));
            }
            menu = menu.child(
                kui_ui::div(ui)
                    .id_u64(lang_item_id(st.id_str, li))
                    .role(kgpui::Role.MenuItem)
                    .aria_label(lname)
                    .tab_index(-1)
                    .w_full()
                    .h(32.0)
                    .px_pad(8.0)
                    .rounded(r_surf)
                    .bg(if is_act { p.hover } else { kgpui::transparent_black() })
                    .hover_bg(p.hover)
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .cursor_pointer()
                    .child(check_box)
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .child(kui_ui::text_el(ui, lname).text_size(14.0).text_color(p.ink).truncate())
                    )
                    .child(kui::ops_note(ui, sub_lbl).whitespace_nowrap())
            );
            li += 1;
        }
        card = card.child(menu);
    }

    return card, st.pending_request;
}

fn demo_translation_full(lang: const u8[:]) -> const u8[:] {
    if lang == "Deutsch" {
        return "Hallo zusammen! Version 4.2 unserer App ist mit einem Offline-Modus zur Prüfung bereit. Erste Tests zeigen eine durchschnittliche Synchronisierung von drei Sekunden. Könnt ihr die Zahlungsansicht bis Donnerstag prüfen? Danke für diesen Sprint.";
    }
    if lang == "Español" {
        return "¡Hola equipo! La versión 4.2 está lista para revisión, con un modo sin conexión. Las primeras pruebas muestran una sincronización media de tres segundos. ¿Podéis revisar las pantallas de pago antes del jueves? Gracias por este sprint.";
    }
    if lang == "日本語" {
        return "こんにちは。 オフラインモードを備えたバージョン4.2の審査準備ができました。 初回テストでは同期に平均3秒かかりました。 木曜日までに支払い画面を確認できますか？ 今スプリントもありがとうございました。";
    }
    if lang == "Português" {
        return "Olá, equipe! A versão 4.2 está pronta para revisão, com modo offline. Os primeiros testes indicam três segundos de sincronização em média. Podem rever os ecrãs de pagamento até quinta-feira? Obrigado por este sprint.";
    }
    "Hello team! Version 4.2 is ready for review, with an offline mode. Early tests show that syncing takes three seconds on average. Could you check the payment screens by Thursday? Thanks for your work this sprint."
}

struct DemoTranslateSlot {
    mt: MessageTranslation = MessageTranslation { id_str: "ai-translate", .. },
    fail_next: bool = false,
    stream_ticket: i64 = 0,
    stream_lang: u8[..48] = [],
    stream_fail: bool = false,
    stream_start: f64 = -1.0,
}

var preview_states: DemoTranslateSlot[24] = [DemoTranslateSlot {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = clamp(ui.preview_slot, 0, 23);
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let p = kui::paint_get();
    let ds .= preview_states[slot];

    var dk: u8[..48] = [];
    format(dk, "demo:ai_translate:s", slot);
    if kui_ui::begin_demo(ui, dk, true) {
        let langs: (const u8[:])[6] = ["English", "Deutsch", "Français", "Español", "日本語", "Português"];
        ds.mt = new(
            "ai-translate",
            "Chloé Nguyen",
            "Bonjour à toute l'équipe ! La version 4.2 de notre app est prête pour la revue, avec un mode hors ligne. Les premiers essais montrent que la synchronisation prend trois secondes en moyenne. Pouvez-vous vérifier les écrans de paiement avant jeudi ? Merci pour ce sprint.",
            langs,
        )
            .with_byline(kui::tr(ui, "Mobile lead, Lyon · Oct 27, 09:14", "移动端负责人，里昂 · 10 月 27 日 09:14"))
            .with_portrait(0);
        copy_48(ds.mt.detected, "French");
        copy_64(ds.mt.credit, "Claude Haiku 5.5");
        ds.fail_next = false;
        ds.stream_ticket = 0;
        ds.stream_start = -1.0;
    }
    copy_128(ds.mt.byline, kui::tr(ui, "Mobile lead, Lyon · Oct 27, 09:14", "移动端负责人，里昂 · 10 月 27 日 09:14"));

    // Advance simulated stream chunks (100ms + i*34ms, error at 280ms)
    if ds.stream_start >= 0.0 && ds.stream_ticket == ds.mt.ticket && ds.mt.has_request {
        let dt = (now - ds.stream_start) as f32;
        if ds.stream_fail {
            if rm || dt >= 0.28 {
                ds.mt.update_translation(ds.stream_ticket, false, "", true);
                ds.stream_start = -1.0;
            } else {
                ui.request_animation_frame();
            }
        } else {
            let full = demo_translation_full(ds.stream_lang);
            let total_dur: f32 = 0.85;
            if rm || dt >= total_dur {
                ds.mt.update_translation(ds.stream_ticket, true, full, true);
                ds.stream_start = -1.0;
            } else {
                let frac = kui_ui::clamp01((dt - 0.10) / (total_dur - 0.10));
                var cut = clamp(round(full.len * frac) as i64, 0, full.len);
                while cut > 0 && cut < full.len && (full[cut] & 0xc0) == 0x80 { cut -= 1; }
                ds.mt.update_translation(ds.stream_ticket, true, full[0..cut], false);
                ui.request_animation_frame();
            }
        }
    }

    let fail_id = kui_ui::eid_hash("ai-translate-fail-next");
    if ui.was_clicked(fail_id) {
        ds.fail_next = true;
    }

    let card, req = ds.mt.render(ui);
    if req.active {
        ds.stream_ticket = req.ticket;
        copy_48(ds.stream_lang, req.language);
        ds.stream_fail = ds.fail_next;
        ds.fail_next = false;
        ds.stream_start = now;
        if rm {
            if ds.stream_fail {
                ds.mt.update_translation(req.ticket, false, "", true);
            } else {
                ds.mt.update_translation(req.ticket, true, demo_translation_full(req.language), true);
            }
            ds.stream_start = -1.0;
        } else {
            ui.request_animation_frame();
        }
    }

    let fail_lbl = kui::tr(ui, "Fail next translation", "模拟下次翻译失败");
    let opt_btn = kui::ops_text_action(ui, fail_id, fail_lbl, false)
        .bg(p.panel)
        .border_1()
        .border_color(p.line);

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(10.0)
        .child(card)
        .child(opt_btn)
}
