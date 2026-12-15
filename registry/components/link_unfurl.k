// LinkUnfurl — Host-resolved link preview composer wrapping Textarea with 350ms URL debounce,
// animated height-collapse preview card, revision-guarded async send, and full ARIA.
// Exact 1:1 pure-K port of KUI registry/src/components/link_unfurl.rs
// and apps/story/src/extra_story/link_unfurl.rs.

namespace kui_link_unfurl;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.draw;
import engine.path;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.brand_mark;
import components.textarea;

struct LinkSample {
    label: u8[..48] = [],
    draft: u8[..256] = [],
}

struct LinkPreview {
    site: u8[..48] = [],
    title: u8[..96] = [],
    description: u8[..160] = [],
    has_art: bool = false,
}

enum LinkUnfurlEventKind {
    None,
    Resolve,
    Cancel,
    Send,
    Open,
    Changed,
}

struct LinkUnfurlEvent {
    kind: LinkUnfurlEventKind = LinkUnfurlEventKind.None,
    id: u64 = 0,
    url: u8[..160] = [],
    text: u8[..256] = [],
}

struct LinkUnfurl {
    textarea: kui_textarea::Textarea = kui_textarea::Textarea {},
    label: u8[..64] = [],
    text: u8[..256] = [],
    has_url: bool = false,
    url: u8[..160] = [],
    has_preview: bool = false,
    preview: LinkPreview = LinkPreview {},
    has_error: bool = false,
    error: u8[..160] = [],
    has_resolve_id: bool = false,
    resolve_id: u64 = 0,
    has_send_id: bool = false,
    send_id: u64 = 0,
    draft_revision: u64 = 0,
    has_sent_revision: bool = false,
    sent_revision: u64 = 0,
    serial: u64 = 0,
    revision: u64 = 0,
    debounce_pending: bool = false,
    debounce_rev: u64 = 0,
    debounce_at: f64 = 0.0,
    open: bool = false,
    auto_open: bool = true,
    visible: bool = true,
    presence: kui_ui::Slide = kui_ui::Slide {},
    simulated: bool = false,
    samples: LinkSample[..12] = [],
    last_event: LinkUnfurlEvent = LinkUnfurlEvent {},
    // Demo-only driver state
    demo_zh: bool = false,
    demo_resolve_id: u64 = 0,
    demo_resolve_at: f64 = 0.0,
    demo_resolve_url: u8[..160] = [],
    demo_send_id: u64 = 0,
    demo_send_at: f64 = 0.0,
    demo_fail_send_once: bool = true,
}

fn cpy48(dst: u8[..48]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 48) { dst.push(s[i]); i += 1; } }
fn cpy64(dst: u8[..64]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 64) { dst.push(s[i]); i += 1; } }
fn cpy96(dst: u8[..96]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 96) { dst.push(s[i]); i += 1; } }
fn cpy160(dst: u8[..160]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 160) { dst.push(s[i]); i += 1; } }
fn cpy256(dst: u8[..256]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 256) { dst.push(s[i]); i += 1; } }

fn link_sample_new(label: const u8[:], draft: const u8[:]) -> LinkSample {
    var s = LinkSample {};
    cpy48(s.label, label);
    cpy256(s.draft, draft);
    s
}

fn link_preview_new(site: const u8[:], title: const u8[:], desc: const u8[:], has_art: bool = false) -> LinkPreview {
    var pv = LinkPreview { has_art: has_art, .. };
    cpy48(pv.site, site);
    cpy96(pv.title, title);
    cpy160(pv.description, desc);
    pv
}

fn is_trim_punct(c: u8) -> bool {
    c == '(' || c == ')' || c == '[' || c == ']' || c == '<' || c == '>'
        || c == ',' || c == '.' || c == ';' || c == '!' || c == '"' || c == '\''
}

fn is_ws(c: u8) -> bool {
    c == ' ' || c == 9 || c == 10 || c == 13
}

fn first_url(text: const u8[:], out: u8[..160]&) -> bool {
    out.resize(0);
    var i: i64 = 0;
    while i < text.len {
        while i < text.len && is_ws(text[i]) { i += 1; }
        let start = i;
        while i < text.len && !is_ws(text[i]) { i += 1; }
        var a = start;
        var b = i;
        while a < b && is_trim_punct(text[a]) { a += 1; }
        while b > a && is_trim_punct(text[b - 1]) { b -= 1; }
        let tok = text[a..b];
        var rest_start: i64 = -1;
        if tok.len >= 8 && tok[0..8] == "https://" { rest_start = 8; }
        else if tok.len >= 7 && tok[0..7] == "http://" { rest_start = 7; }
        if rest_start >= 0 && rest_start < tok.len {
            let c0 = tok[rest_start];
            if c0 != '/' && c0 != '?' {
                cpy160(out, tok);
                return true;
            }
        }
    }
    false
}

fn strip_first_occurrence(hay: const u8[:], needle: const u8[:]) -> u8[..256] {
    var out: u8[..256] = [];
    if needle.len == 0 || needle.len > hay.len {
        cpy256(out, hay);
        return out;
    }
    var i: i64 = 0;
    let lim = hay.len - needle.len;
    while i <= lim {
        if hay[i..(i + needle.len)] == needle {
            var k: i64 = 0;
            while k < i && out.len < 256 { out.push(hay[k]); k += 1; }
            k = i + needle.len;
            while k < hay.len && out.len < 256 { out.push(hay[k]); k += 1; }
            return out;
        }
        i += 1;
    }
    cpy256(out, hay);
    out
}

fn is_blank(s: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < s.len {
        if !is_ws(s[i]) { return false; }
        i += 1;
    }
    true
}

fn new(label: const u8[:]) -> LinkUnfurl {
    var st = LinkUnfurl {
        textarea: kui_textarea::new("link-composer", label),
        auto_open: true,
        visible: true,
        presence: kui_ui::slide_new(0.0),
        simulated: false,
        ..
    };
    cpy64(st.label, label);
    st
}

fn with_simulated(st: LinkUnfurl, val: bool) -> LinkUnfurl {
    LinkUnfurl { simulated: val, ..st }
}

fn with_samples(st: LinkUnfurl, samples: const LinkSample[:]) -> LinkUnfurl {
    var out = st;
    out.samples.resize(samples.len, LinkSample {});
    var i: i64 = 0;
    while i < samples.len { out.samples[i] = samples[i]; i += 1; }
    out
}

fn with_collapsed_previews(st: LinkUnfurl) -> LinkUnfurl {
    LinkUnfurl { auto_open: false, ..st }
}

fn set_visible(st: LinkUnfurl&, visible: bool) { st.visible = visible; }

fn set_initial_draft(st: LinkUnfurl&, text: const u8[:], preview: const LinkPreview&) {
    cpy256(st.text, text);
    st.textarea.set_value(text);
    st.has_url = first_url(text, st.url);
    st.preview = preview;
    st.has_preview = true;
    st.has_error = false;
    st.error.resize(0);
    st.has_resolve_id = false;
    st.debounce_pending = false;
    st.open = st.auto_open;
    st.presence.reset(if st.open { 1.0 } else { 0.0 });
}

fn on_text_changed(st: LinkUnfurl&, next_text: const u8[:], now: f64) {
    if st.text == next_text { return; }
    cpy256(st.text, next_text);
    st.draft_revision += 1;
    var next_url: u8[..160] = [];
    let found = first_url(next_text, next_url);
    if found != st.has_url || (found && next_url != st.url) {
        if st.has_resolve_id {
            let cid = st.resolve_id;
            st.has_resolve_id = false;
            st.last_event = LinkUnfurlEvent { kind: LinkUnfurlEventKind.Cancel, id: cid, .. };
        }
        st.revision += 1;
        st.has_url = found;
        cpy160(st.url, next_url);
        st.has_preview = false;
        st.has_error = false;
        st.error.resize(0);
        st.open = false;
        st.presence.reset(0.0);
        if found {
            st.debounce_pending = true;
            st.debounce_rev = st.revision;
            st.debounce_at = now;
        } else {
            st.debounce_pending = false;
        }
    }
    if st.last_event.kind == LinkUnfurlEventKind.None {
        var ev = LinkUnfurlEvent { kind: LinkUnfurlEventKind.Changed, .. };
        cpy256(ev.text, next_text);
        st.last_event = ev;
    }
}

fn set_text(st: LinkUnfurl&, text: const u8[:], now: f64 = 0.0) {
    st.textarea.set_value(text);
    on_text_changed(st, text, now);
}

fn request_preview(st: LinkUnfurl&) -> u64 {
    if st.has_resolve_id || !st.has_url { return 0; }
    st.serial += 1;
    st.has_resolve_id = true;
    st.resolve_id = st.serial;
    st.debounce_pending = false;
    st.has_error = false;
    st.error.resize(0);
    var ev = LinkUnfurlEvent { kind: LinkUnfurlEventKind.Resolve, id: st.serial, .. };
    cpy160(ev.url, st.url);
    st.last_event = ev;
    st.serial
}

fn resolve_preview_ok(st: LinkUnfurl&, id: u64, pv: const LinkPreview&, rm: bool = false) -> bool {
    if !st.has_resolve_id || st.resolve_id != id { return false; }
    st.has_resolve_id = false;
    st.preview = pv;
    st.has_preview = true;
    st.open = st.auto_open;
    if st.open {
        st.presence.duration(1.0, 0.48, rm);
    }
    st.has_error = false;
    st.error.resize(0);
    true
}

fn resolve_preview_none(st: LinkUnfurl&, id: u64) -> bool {
    if !st.has_resolve_id || st.resolve_id != id { return false; }
    st.has_resolve_id = false;
    st.has_preview = false;
    st.open = false;
    st.presence.reset(0.0);
    true
}

fn resolve_preview_err(st: LinkUnfurl&, id: u64, err_msg: const u8[:]) -> bool {
    if !st.has_resolve_id || st.resolve_id != id { return false; }
    st.has_resolve_id = false;
    st.has_error = true;
    cpy160(st.error, err_msg);
    st.open = false;
    st.presence.reset(0.0);
    true
}

fn send(st: LinkUnfurl&) -> u64 {
    if st.has_send_id || is_blank(st.text) { return 0; }
    st.serial += 1;
    st.has_send_id = true;
    st.send_id = st.serial;
    st.has_sent_revision = true;
    st.sent_revision = st.draft_revision;
    var ev = LinkUnfurlEvent { kind: LinkUnfurlEventKind.Send, id: st.serial, .. };
    cpy256(ev.text, st.text);
    st.last_event = ev;
    st.serial
}

fn resolve_send_ok(st: LinkUnfurl&, id: u64, now: f64 = 0.0) -> bool {
    if !st.has_send_id || st.send_id != id { return false; }
    st.has_send_id = false;
    let had_rev = st.has_sent_revision;
    let rev = st.sent_revision;
    st.has_sent_revision = false;
    st.has_error = false;
    st.error.resize(0);
    if had_rev && rev == st.draft_revision {
        set_text(st, "", now);
    }
    true
}

fn resolve_send_err(st: LinkUnfurl&, id: u64, err_msg: const u8[:]) -> bool {
    if !st.has_send_id || st.send_id != id { return false; }
    st.has_send_id = false;
    st.has_sent_revision = false;
    st.has_error = true;
    cpy160(st.error, err_msg);
    true
}

fn toggle(st: LinkUnfurl&, rm: bool = false) {
    if !st.has_preview { return; }
    st.open = !st.open;
    st.presence.duration(if st.open { 1.0 } else { 0.0 }, if st.open { 0.48 } else { 0.18 }, rm);
}

fn remove_link(st: LinkUnfurl&, now: f64 = 0.0) {
    if !st.has_url { return; }
    let stripped = strip_first_occurrence(st.text, st.url);
    set_text(st, stripped, now);
}

fn paint_alfama_art(ui: kui_ui::Ui&, w: f32, h: f32, dark: bool) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.add_rect(0.0, 0.0, w, h);
    pb.fill_into(dl, if dark { kui_ui::rgb(0x2d354a) } else { kui_ui::rgb(0xe8d9c8) });
    pb.reset();
    pb.add_circle(w * 0.74, h * 0.28, 34.0, 24);
    pb.fill_into(dl, kui_ui::rgb(0xf4c082).opacity(0.45));
    pb.reset();
    pb.add_circle(w * 0.74, h * 0.28, 17.0, 20);
    pb.fill_into(dl, kui_ui::rgb(0xfce3b8).opacity(0.85));
    pb.reset();
    pb.add_rect(0.0, h * 0.56, w, h * 0.18);
    pb.fill_into(dl, if dark { kui_ui::rgb(0x3a526e) } else { kui_ui::rgb(0x88adc4) });
    let roof1 = kui_ui::rgb(0xc66447);
    let roof2 = kui_ui::rgb(0xa94e36);
    let wall1 = if dark { kui_ui::rgb(0xd8c8b6) } else { kui_ui::rgb(0xf7efe4) };
    let wall2 = if dark { kui_ui::rgb(0xc7b199) } else { kui_ui::rgb(0xebd8be) };
    let bw1 = w * 0.28;
    let bw2 = w * 0.36;
    pb.reset(); pb.add_rect(w * 0.03, h * 0.44, bw1, h * 0.56); pb.fill_into(dl, wall1);
    pb.reset();
    pb.move_to(kui_ui::point(w * 0.02, h * 0.44));
    pb.line_to(kui_ui::point(w * 0.03 + bw1 * 0.5, h * 0.27));
    pb.line_to(kui_ui::point(w * 0.04 + bw1, h * 0.44));
    pb.close();
    pb.fill_into(dl, roof1);
    pb.reset(); pb.add_rect(w * 0.34, h * 0.50, bw2, h * 0.50); pb.fill_into(dl, wall2);
    pb.reset();
    pb.move_to(kui_ui::point(w * 0.32, h * 0.50));
    pb.line_to(kui_ui::point(w * 0.34 + bw2 * 0.5, h * 0.34));
    pb.line_to(kui_ui::point(w * 0.36 + bw2, h * 0.50));
    pb.close();
    pb.fill_into(dl, roof2);
    pb.reset(); pb.add_rect(w * 0.72, h * 0.40, w * 0.26, h * 0.60); pb.fill_into(dl, wall1);
    pb.reset();
    pb.move_to(kui_ui::point(w * 0.70, h * 0.40));
    pb.line_to(kui_ui::point(w * 0.85, h * 0.24));
    pb.line_to(kui_ui::point(w * 0.99, h * 0.40));
    pb.close();
    pb.fill_into(dl, roof1);
    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn site_dot(ui: kui_ui::Ui&, site: const u8[:], p: kui::Paint, sz: f32 = 13.0) -> kui_ui::El {
    if site == "Figma" {
        return kui::brand_mark_el(ui, kui::BrandMark.Figma, sz, p.ink);
    }
    let col = if site == "Airbnb" { kui_ui::rgb(0xff5a5f) }
        else if site == "Spotify" { kui_ui::rgb(0x1db954) }
        else { p.bright };
    kui_ui::div(ui).size(sz * 0.77).rounded_full().bg(col).flex_none()
}

fn render(st: LinkUnfurl&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let now = kui_ui::now_secs();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark || ui.dark_mode;

    let tog_id = kui_ui::eid_hash("link-toggle");
    let retry_id = kui_ui::eid_hash("link-retry");
    let rem_id = kui_ui::eid_hash("link-remove");
    let open_id = kui_ui::eid_hash("link-open");
    let send_id = kui_ui::eid_hash("link-send");
    let ex_base = kui_ui::eid_hash("link-example");

    st.last_event = LinkUnfurlEvent {};

    // 350ms URL-change debounce timer
    if st.debounce_pending && st.debounce_rev == st.revision {
        if now - st.debounce_at >= 0.35 || rm {
            st.debounce_pending = false;
            let _ = request_preview(st);
        } else {
            ui.request_animation_frame();
        }
    }

    // Handle sample chip clicks
    var si: i64 = 0;
    while si < st.samples.len {
        if ui.was_clicked(kui_ui::eid_index(ex_base, si)) {
            set_text(st, st.samples[si].draft, now);
        }
        si += 1;
    }

    // Handle toggle, retry, remove, open, send clicks
    if ui.was_clicked(tog_id) { toggle(st, rm); }
    if ui.was_clicked(retry_id) { let _ = request_preview(st); }
    if ui.was_clicked(rem_id) { remove_link(st, now); }
    if ui.was_clicked(open_id) && st.has_url {
        var ev = LinkUnfurlEvent { kind: LinkUnfurlEventKind.Open, .. };
        cpy160(ev.url, st.url);
        st.last_event = ev;
    }
    if ui.was_clicked(send_id) { let _ = send(st); }

    // Render embedded Textarea component
    let field_w = min(540.0, max(200.0, ui.viewport_w - 64.0));
    let ta_el, ta_ev = st.textarea.field.render_control(ui, field_w, kui::FieldCheck.None);
    if ta_ev == kui::FieldEvent.Changed || st.textarea.value() != st.text {
        on_text_changed(st, st.textarea.value(), now);
    }

    let pres_val, pres_moving = st.presence.value(rm);
    if pres_moving { ui.request_animation_frame(); }
    let progress = kui_ui::clamp01(pres_val);

    var panel = kui_ui::div(ui)
        .id("link-unfurl")
        .role(kgpui::Role.Group)
        .w_full()
        .max_w(576.0)
        .pt(16.0)
        .px_pad(if ui.viewport_w < 380.0 { 12.0 } else { 18.0 })
        .pb(12.0)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(8.0)
        .child(ta_el);

    if st.has_url {
        var controls = kui_ui::div(ui).w_full().flex_row().flex_wrap().items_center().gap(8.0);
        if st.has_resolve_id || st.debounce_pending {
            controls = controls.child(
                kui_ui::text_el(ui, kui::tr(ui, "Loading preview…", "正在加载预览…")).text_size(12.0).text_color(p.secondary)
            );
        } else if st.has_preview {
            let hot_tog = ui.is_hovered(tog_id);
            let tog_border = if st.open { p.bright.opacity(0.34) } else if hot_tog { p.faint } else { p.line };
            controls = controls.child(
                kui_ui::div(ui)
                    .id_u64(tog_id)
                    .role(kgpui::Role.Button)
                    .aria_label(st.preview.title)
                    .selected(st.open)
                    .tab_index(0)
                    .h(26.0)
                    .pl(5.0)
                    .pr(10.0)
                    .rounded(13.0)
                    .bg(if st.open { p.bright.opacity(0.11) } else { p.tray })
                    .border_1()
                    .border_color(tog_border)
                    .flex_row()
                    .items_center()
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .flex_none()
                    .child(kui_ui::text_el(ui, st.preview.title).text_size(12.0).font_medium().text_color(p.ink).whitespace_nowrap())
            );
        } else {
            let retry_lbl = kui::tr(ui, "Try preview", "重试预览");
            controls = controls
                .child(kui_ui::text_el(ui, st.url).text_size(12.0).text_color(p.secondary).truncate())
                .child(
                    kui_ui::div(ui)
                        .id_u64(retry_id)
                        .role(kgpui::Role.Button)
                        .aria_label(retry_lbl)
                        .tab_index(0)
                        .h(32.0)
                        .px_pad(10.0)
                        .rounded(rad)
                        .bg(p.panel)
                        .hover_bg(p.hover)
                        .flex_row()
                        .items_center()
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .flex_none()
                        .child(kui_ui::text_el(ui, retry_lbl).text_size(13.0).font_medium().text_color(p.ink).whitespace_nowrap())
                );
        }

        // Remove link button: size(30) Tone::Clear (no bg/border)
        controls = controls.child(
            kui_ui::div(ui)
                .id_u64(rem_id)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Remove link", "移除链接"))
                .tab_index(0)
                .size(30.0)
                .rounded(15.0)
                .hover_bg(p.tray)
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_none()
                .child(kui::glyph_icon(ui, kui::Glyph.Close, 14.0, p.faint))
        );
        panel = panel.child(controls);

        // Preview card with height-collapse animation
        if st.has_preview && (st.open || progress > 0.005) {
            let open_lbl = kui::tr(ui, "Open link", "打开链接");
            var card = kui_ui::div(ui)
                .w_full()
                .max_w(460.0)
                .p(12.0)
                .rounded(rad)
                .bg(p.panel)
                .border_1()
                .border_color(p.line)
                .shadow_sm()
                .flex_col()
                .gap(4.0)
                .child(
                    kui_ui::div(ui).w_full().flex_row().items_center().justify_between().gap(8.0)
                        .child(
                            kui_ui::div(ui).flex_row().items_center().gap(6.0)
                                .child(site_dot(ui, st.preview.site, p, 13.0))
                                .child(kui_ui::text_el(ui, st.preview.site).text_size(12.0).font_medium().text_color(p.secondary).whitespace_nowrap())
                        )
                        .child(
                            kui_ui::div(ui)
                                .id_u64(open_id)
                                .role(kgpui::Role.Button)
                                .aria_label(open_lbl)
                                .tab_index(0)
                                .h(28.0)
                                .px_pad(8.0)
                                .rounded(rad)
                                .bg(p.panel)
                                .border_1()
                                .border_color(p.line)
                                .hover_bg(p.hover)
                                .flex_row()
                                .items_center()
                                .cursor_pointer()
                                .focus_ring(p.focus)
                                .flex_none()
                                .child(kui_ui::text_el(ui, open_lbl).text_size(12.0).font_medium().text_color(p.ink).whitespace_nowrap())
                        )
                )
                .child(kui_ui::text_el(ui, st.preview.title).pt(2.0).text_size(15.0).font_medium().text_color(p.ink))
                .child(kui_ui::text_el(ui, st.preview.description).text_size(13.0).text_color(p.secondary));

            if st.preview.has_art {
                let art_w = min(434.0, max(180.0, ui.viewport_w - 92.0));
                card = card.child(
                    kui_ui::div(ui).mt(6.0).w_full().h(208.0).rounded(6.0).overflow_hidden()
                        .child(paint_alfama_art(ui, art_w, 208.0, dark))
                );
            }

            let target_h: f32 = if st.preview.has_art { 376.0 } else { 156.0 };
            var card_wrap = kui_ui::div(ui).w_full().opacity(progress);
            if progress < 0.995 {
                card_wrap = card_wrap.max_h(target_h * progress).overflow_hidden();
            }
            panel = panel.child(card_wrap.child(card));
        }
    }

    if st.has_error && st.error.len > 0 {
        panel = panel.child(
            kui_ui::div(ui).id("link-error").role(kgpui::Role.Alert).px_pad(18.0).child(
                kui_ui::text_el(ui, st.error).text_size(12.5).text_color(p.danger)
            )
        );
    }

    // Bottom bar: example chips (hide "Try" if empty or viewport_w < 360) + Send button
    var examples = kui_ui::div(ui).flex_row().flex_wrap().items_center().gap(6.0).flex_1().min_w(0.0);
    if st.samples.len > 0 && ui.viewport_w >= 360.0 {
        examples = examples.child(kui_ui::text_el(ui, kui::tr(ui, "Try", "试试")).text_size(12.0).text_color(p.secondary).whitespace_nowrap());
    }
    si = 0;
    while si < st.samples.len {
        let sid = kui_ui::eid_index(ex_base, si);
        examples = examples.child(
            kui_ui::div(ui)
                .id_u64(sid)
                .role(kgpui::Role.Button)
                .aria_label(st.samples[si].label)
                .tab_index(0)
                .h(28.0)
                .px_pad(5.0)
                .rounded(14.0)
                .hover_bg(p.hover)
                .flex_row()
                .items_center()
                .gap(4.0)
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_none()
                .child(site_dot(ui, st.samples[si].label, p, 13.0))
                .child(kui_ui::text_el(ui, st.samples[si].label).text_size(12.0).text_color(p.ink).whitespace_nowrap())
        );
        si += 1;
    }

    let can_send = !st.has_send_id && !is_blank(st.text);
    let send_btn = kui_ui::div(ui)
        .id_u64(send_id)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "Send", "发送"))
        .tab_index(if can_send { 0 } else { -1 })
        .size(36.0)
        .rounded(18.0)
        .bg(p.bright)
        .when(can_send) { it.hover_bg(kui::primary_hover(p, 0.12)).cursor_pointer().focus_ring(p.focus) }
        .opacity(if can_send { 1.0 } else { 0.45 })
        .flex_row()
        .items_center()
        .justify_center()
        .flex_none()
        .child(kui::glyph_icon(ui, kui::Glyph.ArrowUp, 16.0, p.inverse));

    panel = panel.child(
        kui_ui::div(ui).w_full().flex_row().items_center().justify_between().gap(6.0)
            .child(examples)
            .child(send_btn)
    );

    if st.simulated {
        panel = panel.child(
            kui_ui::text_el(ui, kui::tr(ui, "Simulated previews and sending", "模拟预览和发送"))
                .text_size(12.0)
                .text_color(p.secondary)
        );
    }

    panel
}

var preview_states: LinkUnfurl[24] = [LinkUnfurl {}; 24];

fn demo_preview_for(ui: const kui_ui::Ui&, url: const u8[:]) -> LinkPreview {
    if url == "https://airbnb.com/rooms/482139" {
        return link_preview_new(
            "Airbnb",
            kui::tr(ui, "Rooftop loft in Alfama", "阿尔法玛屋顶公寓"),
            kui::tr(ui, "A quiet house for the team · 4 bedrooms in Lisbon", "适合团队聚会的安静小屋 · 里斯本四居室"),
            true,
        );
    }
    if url == "https://figma.com/design/kui-workshop" {
        return link_preview_new(
            "Figma",
            kui::tr(ui, "KUI workshop", "KUI 工作坊"),
            kui::tr(ui, "Design explorations and notes for review.", "供评审的设计探索与说明。"),
            false,
        );
    }
    if url == "https://open.spotify.com/playlist/kui-studio" {
        return link_preview_new(
            "Spotify",
            kui::tr(ui, "Studio listening", "工作室歌单"),
            kui::tr(ui, "A shared playlist for focused work.", "一份适合专注工作的共享歌单。"),
            false,
        );
    }
    link_preview_new(
        kui::tr(ui, "Sample site", "样例网站"),
        kui::tr(ui, "A useful resource", "一份实用资料"),
        kui::tr(ui, "An illustrative preview supplied by the host.", "由宿主提供的模拟链接预览。"),
        false,
    )
}

fn build_demo_unfurl(ui: const kui_ui::Ui&, is_zh: bool) -> LinkUnfurl {
    var samples: LinkSample[>..] = [];
    samples.push(link_sample_new("Airbnb", kui::tr(ui, "Found a place for the offsite, take a look\nhttps://airbnb.com/rooms/482139", "找到了一处团建场地，来看看\nhttps://airbnb.com/rooms/482139")));
    samples.push(link_sample_new("Figma", kui::tr(ui, "Here is the design for review\nhttps://figma.com/design/kui-workshop", "这份设计稿可以评审了\nhttps://figma.com/design/kui-workshop")));
    samples.push(link_sample_new("Spotify", kui::tr(ui, "A playlist for the studio\nhttps://open.spotify.com/playlist/kui-studio", "工作室的歌单\nhttps://open.spotify.com/playlist/kui-studio")));

    var st = new(kui::tr(ui, "Message", "消息"))
        .with_simulated(true)
        .with_samples(samples);
    let init_draft = kui::tr(
        ui,
        "Found a place for the offsite, take a look\nhttps://airbnb.com/rooms/482139",
        "找到了一处团建场地，来看看\nhttps://airbnb.com/rooms/482139",
    );
    let init_pv = demo_preview_for(ui, "https://airbnb.com/rooms/482139");
    set_initial_draft(st, init_draft, init_pv);
    st.demo_zh = is_zh;
    st.demo_fail_send_once = true;
    st
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let g_demo .= preview_states[ui.preview_slot];
    let now = kui_ui::now_secs();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    if kui_ui::begin_demo(ui, "demo:link_unfurl:session") || g_demo.demo_zh != is_zh {
        g_demo = build_demo_unfurl(ui, is_zh);
    }

    // Advance simulated 320ms preview resolve
    if g_demo.demo_resolve_id > 0 {
        if now - g_demo.demo_resolve_at >= 0.32 || rm {
            let rid = g_demo.demo_resolve_id;
            g_demo.demo_resolve_id = 0;
            let pv = demo_preview_for(ui, g_demo.demo_resolve_url);
            let _ = resolve_preview_ok(g_demo, rid, pv, rm);
        } else {
            ui.request_animation_frame();
        }
    }

    // Advance simulated 450ms send (fails once, succeeds on retry)
    if g_demo.demo_send_id > 0 {
        if now - g_demo.demo_send_at >= 0.45 || rm {
            let sid = g_demo.demo_send_id;
            g_demo.demo_send_id = 0;
            if g_demo.demo_fail_send_once {
                g_demo.demo_fail_send_once = false;
                let _ = resolve_send_err(g_demo, sid, kui::tr(ui, "Simulated send failed; draft kept.", "模拟发送失败，草稿已保留。"));
            } else {
                let _ = resolve_send_ok(g_demo, sid, now);
            }
        } else {
            ui.request_animation_frame();
        }
    }

    let panel = render(g_demo, ui);
    if g_demo.last_event.kind == LinkUnfurlEventKind.Resolve {
        g_demo.demo_resolve_id = g_demo.last_event.id;
        g_demo.demo_resolve_at = now;
        cpy160(g_demo.demo_resolve_url, g_demo.last_event.url);
        ui.request_animation_frame();
    } else if g_demo.last_event.kind == LinkUnfurlEventKind.Cancel {
        if g_demo.demo_resolve_id == g_demo.last_event.id { g_demo.demo_resolve_id = 0; }
    } else if g_demo.last_event.kind == LinkUnfurlEventKind.Send {
        g_demo.demo_send_id = g_demo.last_event.id;
        g_demo.demo_send_at = now;
        ui.request_animation_frame();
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
        .child(panel)
}
