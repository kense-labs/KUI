// CredentialPanel — Manage masked provider keys, connection tests, timed reveal,
// copy feedback, inline rotate/add validation with Fold animation, focus restoration,
// and reversible 5-second removal.
// Exact 1:1 pure-K port of KUI registry/src/components/provider_keys.rs
// and apps/story/src/family_story/operations/keys.rs.

namespace kui_provider_keys;

import std;
import math;
import engine.color;
import engine.geom;
import engine.motion;
import engine.draw;
import engine.path;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.editor;
import primitives.family;
import primitives.glyph;
import primitives.brand_mark;
import primitives.clipboard;
import primitives.ops_surface;

struct Provider {
    id: const u8[:] = "",
    name: const u8[:] = "",
    prefix: const u8[:] = "",
    masked: u8[..48] = [],
    last_used_en: const u8[:] = "",
    last_used_zh: const u8[:] = "",
    valid: bool = false,
}

enum KeyActionKind {
    None,
    Test,
    Reveal,
    Copy,
    Remove,
    Restore,
}

struct KeyAction {
    kind: KeyActionKind = KeyActionKind.None,
    provider_idx: i64 = -1,
    secret: u8[..128] = [],
    ticket: u64 = 0,
}

struct RetestKey {
    active: bool = false,
    provider_idx: i64 = -1,
    ticket: u64 = 0,
}

struct Removal {
    active: bool = false,
    mask: u8[..48] = [],
    valid: bool = false,
    ticket: u64 = 0,
    expires_at: f64 = 0.0,
}

struct Form {
    active: bool = false,
    provider_idx: i64 = -1,
    ticket: u64 = 0,
    error_en: const u8[:] = "",
    error_zh: const u8[:] = "",
    has_error: bool = false,
    tried: bool = false,
}

struct CredentialPanel {
    id_str: const u8[:] = "provider-keys",
    providers: Provider[..16] = [],
    editor: kui::Editor = kui::Editor { id: 0 },
    editor_init: bool = false,
    form: Form = Form {},
    last_form_idx: i64 = -1,
    from_header: bool = false,
    serial: u64 = 0,
    revealing_idx: i64 = -1,
    revealing_ticket: u64 = 0,
    revealed_idx: i64 = -1,
    revealed_secret: u8[..128] = [],
    revealed_until: f64 = 0.0,
    retest_tickets: u64[16] = [0; 16],
    retest_starts: f64[16] = [0.0; 16],
    removed: Removal[16] = [Removal {}; 16],
    copied_idx: i64 = -1,
    copied_ok: bool = true,
    copied_ticket: u64 = 0,
    copied_until: f64 = 0.0,
    notice_en: const u8[:] = "",
    notice_zh: const u8[:] = "",
    has_notice: bool = false,
    mask_only_bits: u64 = 0,
    demo_mode: bool = false,
    max_width: f32 = 640.0,
    last_action: KeyAction = KeyAction {},
    last_retest: RetestKey = RetestKey {},
}

fn copy48(s: const u8[:]) -> u8[..48] {
    var out: u8[..48] = [];
    var n = min(s.len, 48);
    while n > 0 && n < s.len && (s[n] & 0xc0) == 0x80 { n -= 1; }
    if n > 0 { out.append(s[0..n]); }
    out
}

fn copy128(s: const u8[:]) -> u8[..128] {
    var out: u8[..128] = [];
    var n = min(s.len, 128);
    while n > 0 && n < s.len && (s[n] & 0xc0) == 0x80 { n -= 1; }
    if n > 0 { out.append(s[0..n]); }
    out
}

fn trim_slice(s: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    var hi: i64 = s.len;
    while lo < hi && (s[lo] == ' ' || s[lo] == '\t' || s[lo] == '\n' || s[lo] == '\r') { lo += 1; }
    while hi > lo && (s[hi - 1] == ' ' || s[hi - 1] == '\t' || s[hi - 1] == '\n' || s[hi - 1] == '\r') { hi -= 1; }
    s[lo..hi]
}

fn starts_with(s: const u8[:], pre: const u8[:]) -> bool {
    if pre.len == 0 { return true; }
    if s.len < pre.len { return false; }
    var i: i64 = 0;
    while i < pre.len {
        if s[i] != pre[i] { return false; }
        i += 1;
    }
    true
}

fn has_whitespace(s: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < s.len {
        if s[i] == ' ' || s[i] == '\t' || s[i] == '\n' || s[i] == '\r' { return true; }
        i += 1;
    }
    false
}

fn ends_with_invalid(s: const u8[:]) -> bool {
    let suf = "invalid";
    if s.len < suf.len { return false; }
    let off = s.len - suf.len;
    var i: i64 = 0;
    while i < suf.len {
        var c = s[off + i];
        if c >= 'A' && c <= 'Z' { c = c + 32; }
        if c != suf[i] { return false; }
        i += 1;
    }
    true
}

fn make_masked(prefix: const u8[:], secret: const u8[:]) -> u8[..48] {
    let tail_start = max(0, secret.len - 4);
    copy48(str(prefix, "••••", secret[tail_start..]))
}

fn console_host_of(id: const u8[:]) -> const u8[:] {
    if id == "anthropic" { return "console.anthropic.com"; }
    if id == "openai" { return "platform.openai.com"; }
    if id == "google" { return "aistudio.google.com"; }
    if id == "mistral" { return "console.mistral.ai"; }
    if id == "xai" { return "console.x.ai"; }
    ""
}

fn utf8_initials(name: const u8[:]) -> u8[..16] {
    var out: u8[..16] = [];
    var words: i64 = 0;
    var in_word = false;
    var off: i64 = 0;
    while off < name.len && words < 2 {
        let cp, nxt = kui_ui::utf8_next(name, off);
        let is_sp = cp == 32 || cp == 9 || cp == 10 || cp == 13;
        if is_sp {
            in_word = false;
        } else if !in_word {
            in_word = true;
            words += 1;
            let span = nxt - off;
            if out.len + span <= 16 {
                out.append(name[off..nxt]);
            }
        }
        if nxt <= off { off += 1; } else { off = nxt; }
    }
    out
}

fn provider_mark_el(ui: kui_ui::Ui&, id: const u8[:], name: const u8[:], ink: kgpui::Hsla) -> kui_ui::El {
    // Exact monochrome Anthropic "A" SVG from Rust provider_keys.rs:1162
    if id == "anthropic" {
        let svg = "<svg fill=\"currentColor\" fill-rule=\"evenodd\" viewBox=\"0 0 24 24\"><path d=\"M13.827 3.52h3.603L24 20h-3.603l-6.57-16.48zm-7.258 0h3.767L16.906 20h-3.674l-1.343-3.461H5.017l-1.344 3.46H0L6.57 3.522zm4.132 9.959L8.453 7.687 6.205 13.48H10.7z\"></path></svg>";
        return kui_ui::svg_el(ui, svg, 20.0, 24.0, ink);
    }
    if id == "openai" { return kui::brand_mark_el(ui, kui::BrandMark.OpenAi, 20.0, ink); }
    if id == "google" { return kui::brand_mark_el(ui, kui::BrandMark.Gemini, 20.0, ink); }
    if id == "mistral" { return kui::brand_mark_el(ui, kui::BrandMark.Mistral, 20.0, ink); }
    if id == "xai" { return kui::brand_mark_el(ui, kui::BrandMark.XAi, 20.0, ink); }
    kui_ui::div(ui)
        .size(20.0)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, utf8_initials(name)).text_size(11.0).font_semibold().text_color(ink).whitespace_nowrap())
}

fn paint_rotate_mark(ui: kui_ui::Ui&, ink: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let starts: f32[2] = [0.45, (PI as f32) + 0.45];
    var s: i64 = 0;
    while s < 2 {
        pb.reset();
        var i: i64 = 0;
        while i <= 20 {
            let a: f32 = starts[s] + 2.52 * i / 20.0;
            let q = kui_ui::point(8.0 + 5.7 * cos(a), 8.0 + 5.7 * sin(a));
            if i == 0 { pb.move_to(q); } else { pb.line_to(q); }
            i += 1;
        }
        pb.stroke_into(dl, 1.35, ink);
        s += 1;
    }
    pb.reset();
    pb.move_to(kui_ui::point(2.0, 3.0));
    pb.line_to(kui_ui::point(2.0, 7.2));
    pb.line_to(kui_ui::point(6.0, 7.2));
    pb.move_to(kui_ui::point(14.0, 13.0));
    pb.line_to(kui_ui::point(14.0, 8.8));
    pb.line_to(kui_ui::point(10.0, 8.8));
    pb.stroke_into(dl, 1.35, ink);
    kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices)
}

fn paint_unset_ring(ui: kui_ui::Ui&, ink: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    var i: i64 = 0;
    while i < 9 {
        pb.reset();
        var step: i64 = 0;
        while step <= 3 {
            let a: f32 = TAU * (i + 0.55 * step / 3.0) / 9.0;
            let q = kui_ui::point(6.5 + 5.4 * cos(a), 6.5 + 5.4 * sin(a));
            if step == 0 { pb.move_to(q); } else { pb.line_to(q); }
            step += 1;
        }
        pb.stroke_into(dl, 1.0, ink);
        i += 1;
    }
    kui_ui::canvas_el(ui, 13.0, 13.0, dl.vertices)
}

fn new(id: const u8[:] = "provider-keys") -> CredentialPanel {
    CredentialPanel {
        id_str: id,
        providers: [],
        editor: kui::editor_new(str(id, "-key-editor"), kui::InputMode.Password, "Provider key"),
        editor_init: true,
        form: Form {},
        last_form_idx: -1,
        from_header: false,
        serial: 0,
        revealing_idx: -1,
        revealing_ticket: 0,
        revealed_idx: -1,
        revealed_secret: [],
        revealed_until: 0.0,
        retest_tickets: [0; 16],
        retest_starts: [0.0; 16],
        removed: [Removal {}; 16],
        copied_idx: -1,
        copied_ok: true,
        copied_ticket: 0,
        copied_until: 0.0,
        notice_en: "",
        notice_zh: "",
        has_notice: false,
        mask_only_bits: 0,
        demo_mode: false,
        max_width: 640.0,
        last_action: KeyAction {},
        last_retest: RetestKey {},
    }
}

fn with_providers(cp: CredentialPanel, list: const Provider[:]) -> CredentialPanel {
    var out = cp;
    let n = min(16, list.len);
    out.providers.resize(n, Provider {});
    var i: i64 = 0;
    while i < n {
        out.providers[i] = list[i];
        i += 1;
    }
    out
}

fn with_mask_only(cp: CredentialPanel, provider_id: const u8[:]) -> CredentialPanel {
    var out = cp;
    var i: i64 = 0;
    while i < out.providers.len && i < 16 {
        if out.providers[i].id == provider_id {
            out.mask_only_bits |= (1 << (i as u64));
        }
        i += 1;
    }
    out
}

fn with_max_width(cp: CredentialPanel, width: f32) -> CredentialPanel {
    var out = cp;
    out.max_width = max(260.0, width);
    out
}

fn with_demo_inputs(cp: CredentialPanel) -> CredentialPanel {
    var out = cp;
    out.demo_mode = true;
    out
}

fn next_ticket(cp: CredentialPanel&) -> u64 {
    cp.serial += 1;
    cp.serial
}

fn awaiting(cp: const CredentialPanel&, ticket: u64) -> bool {
    cp.form.active && cp.form.ticket == ticket && ticket != 0
}

fn format_error_msg(prov: const Provider&, key: const u8[:], ui: const kui_ui::Ui&) -> u8[..128], bool {
    var out: u8[..128] = [];
    if prov.prefix.len > 0 && !starts_with(key, prov.prefix) {
        out.append(prov.name);
        out.append(kui::tr(ui, " keys start with ", " 密钥需以以下前缀开头 "));
        out.append(prov.prefix);
        return out, true;
    }
    if kui::utf8_char_count(key) < 8 || has_whitespace(key) {
        out.append(kui::tr(ui, "Use at least 8 characters, without spaces.", "请输入至少 8 个字符，不能包含空格。"));
        return out, true;
    }
    return out, false;
}

fn edit_button_id(base: u64, prov: const Provider&, idx: i64) -> u64 {
    if prov.masked.len == 0 {
        return kui_ui::eid_index(kui_ui::eid_child(base, "add"), idx);
    }
    kui_ui::eid_index(kui_ui::eid_child(base, "rotate"), idx)
}

fn close_form(cp: CredentialPanel&, ui: kui_ui::Ui&, base: u64, kb_focus: bool) {
    if cp.form.active {
        let idx = cp.form.provider_idx;
        cp.form.active = false;
        cp.form.ticket = 0;
        cp.form.has_error = false;
        cp.form.tried = false;
        var has_unset = false;
        var i: i64 = 0;
        while i < cp.providers.len {
            if cp.providers[i].masked.len == 0 && !cp.removed[i].active {
                has_unset = true;
                break;
            }
            i += 1;
        }
        if cp.from_header && has_unset {
            ui.set_focus(kui_ui::eid_child(base, "header-add"), kb_focus);
        } else if idx >= 0 && idx < cp.providers.len {
            ui.set_focus(edit_button_id(base, cp.providers[idx], idx), kb_focus);
        }
    }
    cp.editor.set_text("");
}

fn open_form(cp: CredentialPanel&, idx: i64, from_header: bool, ui: kui_ui::Ui&, base: u64) {
    if idx < 0 || idx >= cp.providers.len || cp.removed[idx].active { return; }
    if cp.form.active && cp.form.provider_idx == idx {
        close_form(cp, ui, base, ui.click_from_keyboard);
        return;
    }
    cp.revealing_idx = -1;
    cp.revealed_idx = -1;
    cp.has_notice = false;
    cp.from_header = from_header;
    cp.last_form_idx = idx;
    cp.form = Form {
        active: true,
        provider_idx: idx,
        ticket: 0,
        error_en: "",
        error_zh: "",
        has_error: false,
        tried: false,
    };
    cp.editor.masked = !cp.demo_mode;
    cp.editor.set_text("");
    ui.set_focus(cp.editor.id, true);
}

fn submit_form(cp: CredentialPanel&, ui: kui_ui::Ui&) {
    if !cp.form.active || cp.form.ticket != 0 { return; }
    let idx = cp.form.provider_idx;
    if idx < 0 || idx >= cp.providers.len { return; }
    let trimmed = trim_slice(cp.editor.text_value());
    let _, has_err = format_error_msg(cp.providers[idx], trimmed, ui);
    if has_err {
        cp.form.tried = true;
        return;
    }
    let tkt = next_ticket(cp);
    cp.form.ticket = tkt;
    cp.form.has_error = false;
    cp.last_action = KeyAction {
        kind: KeyActionKind.Test,
        provider_idx: idx,
        secret: copy128(trimmed),
        ticket: tkt,
    };
    ui.request_animation_frame();
}

fn tested(cp: CredentialPanel&, ui: kui_ui::Ui&, ticket: u64, ok: bool, masked: const u8[:]) {
    if !cp.awaiting(ticket) { return; }
    let idx = cp.form.provider_idx;
    let base = kui_ui::eid_hash(cp.id_str);
    cp.form.ticket = 0;
    if ok && idx >= 0 && idx < cp.providers.len {
        cp.providers[idx].masked = copy48(masked);
        cp.providers[idx].valid = true;
        cp.providers[idx].last_used_en = "Tested just now";
        cp.providers[idx].last_used_zh = "刚刚验证";
        cp.retest_tickets[idx] = 0;
        cp.notice_en = "Key connected and saved.";
        cp.notice_zh = "密钥已验证并保存。";
        cp.has_notice = true;
        close_form(cp, ui, base, true);
    } else {
        cp.form.has_error = true;
        cp.form.error_en = "Connection rejected. Check the key and retry.";
        cp.form.error_zh = "验证失败。请检查密钥后重试。";
        ui.set_focus(cp.editor.id, true);
    }
    ui.request_animation_frame();
}

fn retested(cp: CredentialPanel&, ui: kui_ui::Ui&, ticket: u64, ok: bool) {
    if ticket == 0 { return; }
    var i: i64 = 0;
    while i < cp.providers.len && i < 16 {
        if cp.retest_tickets[i] == ticket {
            cp.retest_tickets[i] = 0;
            if cp.providers[i].masked.len > 0 {
                cp.providers[i].valid = ok;
                cp.providers[i].last_used_en = if ok { "Tested just now" } else { "Rejected just now" };
                cp.providers[i].last_used_zh = if ok { "刚刚验证" } else { "刚刚被拒绝" };
            }
            cp.notice_en = if ok { "Tested just now" } else { "Rejected just now" };
            cp.notice_zh = if ok { "刚刚验证" } else { "刚刚被拒绝" };
            cp.has_notice = true;
            ui.request_animation_frame();
            return;
        }
        i += 1;
    }
}

fn revealed(cp: CredentialPanel&, ui: kui_ui::Ui&, ticket: u64, provider_idx: i64, secret: const u8[:]) {
    if cp.revealing_idx != provider_idx || cp.revealing_ticket != ticket { return; }
    cp.revealing_idx = -1;
    cp.revealing_ticket = 0;
    cp.revealed_idx = provider_idx;
    cp.revealed_secret = copy128(secret);
    cp.revealed_until = kui_ui::now_secs() + 5.0;
    ui.request_animation_frame();
}

fn copy_finished(cp: CredentialPanel&, ui: kui_ui::Ui&, provider_idx: i64, ok: bool) {
    let tkt = next_ticket(cp);
    cp.copied_idx = provider_idx;
    cp.copied_ok = ok;
    cp.copied_ticket = tkt;
    cp.copied_until = kui_ui::now_secs() + 1.5;
    cp.has_notice = true;
    cp.notice_en = if ok { "Key copied." } else { "Clipboard unavailable." };
    cp.notice_zh = if ok { "密钥已复制。" } else { "剪贴板不可用。" };
    ui.request_animation_frame();
}

fn render(cp: CredentialPanel&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(cp.id_str);
    let now = kui_ui::now_secs();
    cp.last_action = KeyAction {};
    cp.last_retest = RetestKey {};

    if !cp.editor_init || cp.editor.id == 0 {
        cp.editor = kui::editor_new(str(cp.id_str, "-key-editor"), kui::InputMode.Password, "Provider key");
        cp.editor_init = true;
    }

    let n_prov = cp.providers.len;
    let hdr_add_id = kui_ui::eid_child(base, "header-add");
    let status_ns = kui_ui::eid_child(base, "status");
    let add_ns = kui_ui::eid_child(base, "add");
    let reveal_ns = kui_ui::eid_child(base, "reveal");
    let copy_ns = kui_ui::eid_child(base, "copy");
    let rotate_ns = kui_ui::eid_child(base, "rotate");
    let remove_ns = kui_ui::eid_child(base, "remove");
    let undo_ns = kui_ui::eid_child(base, "undo");
    let cancel_ns = kui_ui::eid_child(base, "cancel");
    let test_ns = kui_ui::eid_child(base, "test");
    let sample_ns = kui_ui::eid_child(base, "sample");
    let fold_ns = kui_ui::eid_child(base, "credential-form");
    let fold_body_ns = kui_ui::eid_child(base, "credential-form-body");

    // 1. Expire timed reveal, copy, and 5s removal windows (ALWAYS request animation frames while active!)
    var need_raf = false;
    if cp.revealed_idx >= 0 {
        if now >= cp.revealed_until {
            cp.revealed_idx = -1;
            cp.revealed_secret.resize(0);
        } else {
            need_raf = true;
        }
    }
    if cp.copied_idx >= 0 {
        if now >= cp.copied_until {
            cp.copied_idx = -1;
        } else {
            need_raf = true;
        }
    }
    var ei: i64 = 0;
    while ei < n_prov && ei < 16 {
        if cp.removed[ei].active {
            if now >= cp.removed[ei].expires_at {
                cp.removed[ei].active = false;
                cp.removed[ei].mask.resize(0);
                let undo_id = kui_ui::eid_index(undo_ns, ei);
                if ui.is_focused(undo_id) {
                    ui.set_focus(kui_ui::eid_index(add_ns, ei), true);
                }
                cp.last_action = KeyAction { kind: KeyActionKind.Remove, provider_idx: ei, .. };
            } else {
                need_raf = true;
            }
        }
        if cp.retest_tickets[ei] != 0 {
            need_raf = true;
        }
        ei += 1;
    }
    if cp.form.active && cp.form.ticket != 0 {
        need_raf = true;
    }

    // 2. Active form editor input
    if cp.form.active && cp.form.provider_idx >= 0 && cp.form.provider_idx < n_prov {
        let fidx = cp.form.provider_idx;
        let fprov = cp.providers[fidx];
        cp.editor.placeholder = if fprov.id == "anthropic" {
            "sk-ant-api03-…"
        } else if fprov.id == "openai" {
            "sk-proj-…"
        } else if fprov.id == "google" {
            "AIza…"
        } else if fprov.id == "xai" {
            "xai-…"
        } else {
            kui::tr(ui, "Paste a key", "粘贴密钥")
        };
        let ev = cp.editor.handle_input(ui);
        match ev {
            Changed => {
                cp.form.ticket = 0;
                cp.form.has_error = false;
                cp.form.tried = false;
            },
            Submitted => submit_form(cp, ui),
            Cancelled => close_form(cp, ui, base, true),
            _ => {},
        }
    }

    // 3. First unset provider for header Add key button
    var first_unset: i64 = -1;
    var ui_i: i64 = 0;
    while ui_i < n_prov {
        if cp.providers[ui_i].masked.len == 0 && !cp.removed[ui_i].active {
            first_unset = ui_i;
            break;
        }
        ui_i += 1;
    }

    if first_unset >= 0 && ui.was_clicked(hdr_add_id) {
        open_form(cp, first_unset, true, ui, base);
    }

    // 4. Row action clicks
    var ai: i64 = 0;
    while ai < n_prov {
        let status_id = kui_ui::eid_index(status_ns, ai);
        let add_id = kui_ui::eid_index(add_ns, ai);
        let reveal_id = kui_ui::eid_index(reveal_ns, ai);
        let copy_id = kui_ui::eid_index(copy_ns, ai);
        let rotate_id = kui_ui::eid_index(rotate_ns, ai);
        let remove_id = kui_ui::eid_index(remove_ns, ai);
        let undo_id = kui_ui::eid_index(undo_ns, ai);
        let cancel_id = kui_ui::eid_index(cancel_ns, ai);
        let test_id = kui_ui::eid_index(test_ns, ai);
        let sample_id = kui_ui::eid_index(sample_ns, ai);

        if ui.was_clicked(status_id) && cp.providers[ai].masked.len > 0 && cp.retest_tickets[ai] == 0 {
            let tkt = next_ticket(cp);
            cp.retest_tickets[ai] = tkt;
            cp.retest_starts[ai] = now;
            cp.last_retest = RetestKey { active: true, provider_idx: ai, ticket: tkt };
            need_raf = true;
        }
        if ui.was_clicked(add_id) || ui.was_clicked(rotate_id) {
            open_form(cp, ai, false, ui, base);
        }
        if ui.was_clicked(reveal_id) {
            let again = cp.revealed_idx == ai || cp.revealing_idx == ai;
            cp.revealed_idx = -1;
            cp.revealed_secret.resize(0);
            cp.revealing_idx = -1;
            cp.revealing_ticket = 0;
            if !again {
                let tkt = next_ticket(cp);
                cp.revealing_idx = ai;
                cp.revealing_ticket = tkt;
                cp.last_action = KeyAction { kind: KeyActionKind.Reveal, provider_idx: ai, ticket: tkt, .. };
            }
        }
        if ui.was_clicked(copy_id) && cp.providers[ai].masked.len > 0 {
            cp.last_action = KeyAction { kind: KeyActionKind.Copy, provider_idx: ai, .. };
        }
        if ui.was_clicked(remove_id) && cp.providers[ai].masked.len > 0 {
            let tkt = next_ticket(cp);
            cp.removed[ai] = Removal {
                active: true,
                mask: cp.providers[ai].masked,
                valid: cp.providers[ai].valid,
                ticket: tkt,
                expires_at: now + 5.0,
            };
            cp.providers[ai].masked.resize(0);
            if cp.form.active && cp.form.provider_idx == ai {
                cp.form.active = false;
                cp.form.ticket = 0;
                cp.editor.set_text("");
            }
            if cp.revealed_idx == ai {
                cp.revealed_idx = -1;
                cp.revealed_secret.resize(0);
            }
            cp.revealing_idx = -1;
            cp.retest_tickets[ai] = 0;
            cp.has_notice = true;
            cp.notice_en = "Key removed. Undo for five seconds.";
            cp.notice_zh = "密钥已移除，可在五秒内撤销。";
            ui.set_focus(undo_id, ui.click_from_keyboard);
            need_raf = true;
        }
        if ui.was_clicked(undo_id) && cp.removed[ai].active {
            cp.providers[ai].masked = cp.removed[ai].mask;
            cp.providers[ai].valid = cp.removed[ai].valid;
            cp.removed[ai].active = false;
            cp.removed[ai].mask.resize(0);
            cp.has_notice = true;
            cp.notice_en = "Key restored.";
            cp.notice_zh = "密钥已恢复。";
            ui.set_focus(remove_id, ui.click_from_keyboard);
            cp.last_action = KeyAction { kind: KeyActionKind.Restore, provider_idx: ai, .. };
        }
        if ui.was_clicked(cancel_id) {
            close_form(cp, ui, base, ui.click_from_keyboard);
        }
        if ui.was_clicked(test_id) {
            submit_form(cp, ui);
        }
        if cp.demo_mode && ui.was_clicked(sample_id) {
            let samp = str(cp.providers[ai].prefix, "sample-workspace-7a2b");
            cp.editor.set_text(samp);
            cp.form.has_error = false;
            cp.form.tried = false;
            ui.set_focus(cp.editor.id, true);
        }
        ai += 1;
    }

    // Responsive breakpoint matching Rust: card width < 560px!
    let card_b = ui.bounds_of(base);
    let eff_w = if card_b.size.width > 1.0 { card_b.size.width } else { min(cp.max_width, ui.viewport_w) };
    let small = eff_w < 560.0;

    // 5. Header
    let sub_txt = if cp.demo_mode {
        kui::tr(ui, "Sample keys for this workspace. Connection tests run locally.", "此工作区使用示例密钥，连接测试仅在本地运行。")
    } else {
        kui::tr(ui, "Manage the provider keys used by this workspace.", "管理此工作区使用的提供商密钥。")
    };

    var hdr_add_btn = kui_ui::div(ui)
        .id_u64(hdr_add_id)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "Add a provider key", "添加提供商密钥"))
        .tab_index(if first_unset >= 0 { 0 } else { -1 })
        .flex_none()
        .h(36.0)
        .px_pad(11.0)
        .rounded(r)
        .border_1()
        .border_color(p.line)
        .opacity(if first_unset >= 0 { 1.0 } else { 0.45 })
        .flex_row()
        .items_center()
        .gap(6.0)
        .focus_ring(p.focus)
        .child(kui::glyph_icon(ui, kui::Glyph.Plus, 15.0, p.ink))
        .child(kui_ui::text_el(ui, kui::tr(ui, "Add key", "添加密钥")).text_size(13.0).text_color(p.ink).whitespace_nowrap());

    if first_unset >= 0 {
        hdr_add_btn = hdr_add_btn.cursor_pointer().hover_bg(p.hover);
    } else {
        hdr_add_btn = hdr_add_btn
            .cursor(kgpui::CursorStyle.Arrow)
            .aria_description(kui::tr(ui, "All providers have keys", "所有提供商均已设置密钥"));
    }

    let head = kui_ui::div(ui)
        .w_full()
        .p(20.0)
        .gap(12.0)
        .flex_row()
        .items_start()
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w(0.0)
                .flex_col()
                .gap(2.0)
                .child(kui::ops_title(ui, kui::tr(ui, "Provider keys", "提供商密钥")).text_size(15.0))
                .child(kui::ops_note(ui, sub_txt).text_size(13.0))
        )
        .child(hdr_add_btn);

    // 6. Provider rows
    var list = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(base, "provider-list"))
        .role(kgpui::Role.List)
        .w_full()
        .flex_col();

    let status_swap_ns = kui_ui::eid_child(base, "provider-status");
    let meta_swap_ns = kui_ui::eid_child(base, "provider-meta");

    var ri: i64 = 0;
    while ri < n_prov {
        let prov = cp.providers[ri];
        let is_unset = prov.masked.len == 0;
        let is_removed = cp.removed[ri].active;
        let is_retesting = cp.retest_tickets[ri] != 0;
        let is_revealed = cp.revealed_idx == ri;
        let is_mask_only = ((cp.mask_only_bits >> (ri as u64)) & 1) != 0;
        let form_open_here = cp.form.active && cp.form.provider_idx == ri;

        let mark = kui_ui::div(ui)
            .size(20.0)
            .flex_none()
            .flex_row()
            .items_center()
            .justify_center()
            .child(provider_mark_el(ui, prov.id, prov.name, p.ink));

        let host = console_host_of(prov.id);
        var key_buf: u8[..128] = [];
        if is_revealed {
            key_buf.append(cp.revealed_secret);
        } else if is_unset {
            if host.len > 0 {
                key_buf.append(kui::tr(ui, "Get one at ", "获取密钥："));
                key_buf.append(host);
            } else {
                key_buf.append(kui::tr(ui, "No key yet", "尚无密钥"));
            }
        } else {
            key_buf.append(prov.masked);
        }

        var key_el = kui_ui::text_el(ui, key_buf)
            .text_size(13.0)
            .line_height(19.0)
            .text_color(p.secondary)
            .truncate();
        if !is_unset { key_el = key_el.font_mono(); }

        // Status indicator (FIXED glyph_spinner argument order: size_px=13.0 FIRST, phase SECOND!)
        let status_id = kui_ui::eid_index(status_ns, ri);
        let status_txt = if is_retesting {
            kui::tr(ui, "Testing…", "验证中…")
        } else if is_unset {
            kui::tr(ui, "Not set", "未设置")
        } else if prov.valid {
            kui::tr(ui, "Connected", "已连接")
        } else {
            kui::tr(ui, "Invalid", "无效")
        };

        let status_icon = if is_retesting {
            let fps: f32 = if rm { 1.6 } else { 0.85 };
            let elapsed = max(0.0, (now - cp.retest_starts[ri]) as f32);
            let turn = (elapsed / fps) - floor(elapsed / fps);
            need_raf = true;
            kui::glyph_spinner(ui, 13.0, turn, p.secondary)
        } else if is_unset {
            paint_unset_ring(ui, p.faint)
        } else if prov.valid {
            kui_ui::div(ui)
                .size(13.0)
                .flex_none()
                .rounded_full()
                .border_1()
                .border_color(p.success)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::glyph_icon(ui, kui::Glyph.Check, 9.0, p.success))
        } else {
            kui_ui::div(ui)
                .size(13.0)
                .flex_none()
                .rounded_full()
                .border_1()
                .border_color(p.danger)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::glyph_icon(ui, kui::Glyph.Alert, 9.0, p.danger))
        };

        let status_label_swap = kui::ops_swap_label(ui, kui_ui::eid_index(status_swap_ns, ri), status_txt, 13.0, p.secondary, 18.0, false);
        var status_el = kui_ui::div(ui)
            .flex_row()
            .items_center()
            .gap(5.0)
            .h(24.0)
            .px_pad(4.0)
            .rounded(r)
            .child(status_icon)
            .child(status_label_swap);
        if !is_unset {
            status_el = status_el
                .id_u64(status_id)
                .role(kgpui::Role.Button)
                .aria_label(str(kui::tr(ui, "Test connection", "测试连接"), " · ", prov.name))
                .tab_index(0)
                .cursor_pointer()
                .hover_bg(p.hover)
                .focus_ring(p.focus);
        }

        let meta_txt = if is_removed {
            kui::tr(ui, "Removed just now", "刚刚移除")
        } else if is_unset {
            ""
        } else {
            kui::tr(ui, prov.last_used_en, prov.last_used_zh)
        };
        let meta_el = kui::ops_swap_label(ui, kui_ui::eid_index(meta_swap_ns, ri), meta_txt, 12.0, p.secondary, 17.0, true);

        // Actions (32x32, 16px icons, full "{action} · {prov.name}" aria_label, eye+slash, aria_toggled/expanded)
        let actions = if is_removed {
            let undo_id = kui_ui::eid_index(undo_ns, ri);
            kui_ui::div(ui)
                .flex_none()
                .child(
                    kui::ops_text_action(ui, undo_id, kui::tr(ui, "Undo", "撤销"), false)
                        .aria_label(str(kui::tr(ui, "Undo removal", "撤销移除"), " · ", prov.name))
                )
        } else if is_unset {
            let add_id = kui_ui::eid_index(add_ns, ri);
            kui_ui::div(ui)
                .flex_none()
                .child(
                    kui::ops_action(ui, add_id, str(kui::tr(ui, "Add key", "添加密钥"), " · ", prov.name), false)
                        .h(32.0)
                        .px_pad(9.0)
                        .gap(6.0)
                        .border_1()
                        .border_color(p.line)
                        .expanded(form_open_here)
                        .child(kui::glyph_icon(ui, kui::Glyph.Plus, 14.0, p.ink))
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Add key", "添加密钥")).text_size(12.0).text_color(p.ink).whitespace_nowrap())
                )
        } else {
            let reveal_id = kui_ui::eid_index(reveal_ns, ri);
            let copy_id = kui_ui::eid_index(copy_ns, ri);
            let rotate_id = kui_ui::eid_index(rotate_ns, ri);
            let remove_id = kui_ui::eid_index(remove_ns, ri);
            let is_cp = cp.copied_idx == ri;

            var act_row = kui_ui::div(ui).flex_none().flex_row().items_center().gap(2.0);
            if !is_mask_only {
                let rev_lbl = str(
                    if is_revealed { kui::tr(ui, "Hide key", "隐藏密钥") } else { kui::tr(ui, "Reveal key", "显示密钥") },
                    " · ",
                    prov.name
                );
                let eye_el = if is_revealed {
                    kui_ui::div(ui)
                        .relative()
                        .size(16.0)
                        .child(kui::glyph_icon(ui, kui::Glyph.Eye, 16.0, p.secondary))
                        .child(kui_ui::div(ui).absolute().inset_0().child(kui::glyph_icon(ui, kui::Glyph.Slash, 16.0, p.secondary)))
                } else {
                    kui::glyph_icon(ui, kui::Glyph.Eye, 16.0, p.secondary)
                };
                var rev_btn = kui::ops_action(ui, reveal_id, rev_lbl, false)
                    .relative()
                    .size(32.0)
                    .aria_toggled(if is_revealed { kgpui::Toggled.True } else { kgpui::Toggled.False })
                    .child(eye_el);
                if is_revealed && !rm {
                    let frac = kui_ui::clamp01(((cp.revealed_until - now) / 5.0) as f32);
                    need_raf = true;
                    rev_btn = rev_btn.child(
                        kui_ui::div(ui)
                            .absolute()
                            .top(1.0)
                            .right(1.0)
                            .child(kui::glyph_countdown_ring(ui, 10.0, frac, kgpui::transparent_black(), p.secondary))
                    );
                }

                let cp_lbl = str(kui::tr(ui, "Copy key", "复制密钥"), " · ", prov.name);
                let cp_glyph = if is_cp { if cp.copied_ok { kui::Glyph.Check } else { kui::Glyph.Alert } } else { kui::Glyph.Copy };
                let cp_col = if is_cp { if cp.copied_ok { p.success } else { p.danger } } else { p.secondary };
                let cp_btn = kui::ops_action(ui, copy_id, cp_lbl, false)
                    .size(32.0)
                    .child(kui::glyph_icon(ui, cp_glyph, 16.0, cp_col));

                act_row = act_row.child(rev_btn).child(cp_btn);
            }

            let rot_btn = kui::ops_action(ui, rotate_id, str(kui::tr(ui, "Rotate key", "更换密钥"), " · ", prov.name), false)
                .size(32.0)
                .expanded(form_open_here)
                .child(paint_rotate_mark(ui, p.secondary));

            let rem_btn = kui::ops_action(ui, remove_id, str(kui::tr(ui, "Remove key", "移除密钥"), " · ", prov.name), false)
                .size(32.0)
                .child(kui::glyph_icon(ui, kui::Glyph.Trash, 16.0, p.secondary));

            act_row.child(rot_btn).child(rem_btn)
        };

        let main_row = if small {
            kui_ui::div(ui)
                .w_full()
                .flex_col()
                .gap(2.0)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .gap(12.0)
                        .child(mark)
                        .child(kui_ui::div(ui).flex_1().min_w(0.0).child(kui::ops_title(ui, prov.name).whitespace_nowrap().truncate()))
                        .child(status_el)
                )
                .child(kui_ui::div(ui).pl(32.0).child(key_el))
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .pl(32.0)
                        .flex_row()
                        .flex_wrap()
                        .items_center()
                        .justify_between()
                        .gap(2.0)
                        .child(meta_el)
                        .child(actions)
                )
        } else {
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(12.0)
                .child(mark)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w(0.0)
                        .flex_col()
                        .gap(0.0)
                        .child(kui::ops_title(ui, prov.name).whitespace_nowrap())
                        .child(key_el)
                )
                .child(
                    kui_ui::div(ui)
                        .min_w(94.0)
                        .flex_none()
                        .flex_col()
                        .gap(0.0)
                        .child(status_el)
                        .child(meta_el)
                )
                .child(actions)
        };

        var row_wrap = kui_ui::div(ui)
            .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "provider-row"), ri))
            .role(kgpui::Role.ListItem)
            .w_full()
            .px_pad(20.0)
            .py_pad(12.0)
            .border_t_1()
            .border_color(p.line)
            .flex_col()
            .child(main_row);

        // Measured-height Fold on inline credential form (0.24s, estimate 160 small / 104 wide)
        let fid = kui_ui::eid_index(fold_ns, ri);
        let fbid = kui_ui::eid_index(fold_body_ns, ri);
        let est_h: f32 = if small { 160.0 } else { 104.0 };
        var fold_a: f32 = if form_open_here { 1.0 } else { 0.0 };
        var saved_h: f32 = est_h;
        let fb = ui.bounds_of(fbid);
        {
            let fs .= ui.state_of(fid);
            if !fs.initialized {
                fs.initialized = true;
                fs.primary_slide.reset(fold_a);
                fs.float_val = est_h;
            }
            if fb.size.height > 1.0 { fs.float_val = fb.size.height; }
            saved_h = max(1.0, fs.float_val);
            fs.primary_slide.duration(if form_open_here { 1.0 } else { 0.0 }, 0.24, rm);
            let fv, fa = fs.primary_slide.value(rm);
            fold_a = kui_ui::clamp01(fv);
            if fa { need_raf = true; }
        }

        if (form_open_here || fold_a > 0.001) && cp.last_form_idx == ri {
            let pending = form_open_here && cp.form.ticket != 0;
            let trimmed_val = trim_slice(cp.editor.text_value());
            var live_err_buf: u8[..128] = [];
            var has_live_err = false;
            if form_open_here && (trimmed_val.len > 0 || cp.form.tried) {
                let eb, he = format_error_msg(prov, trimmed_val, ui);
                live_err_buf = eb;
                has_live_err = he;
            }
            let any_err = (form_open_here && cp.form.has_error) || has_live_err;

            var form_lbl: u8[..96] = [];
            if is_unset {
                form_lbl.append(prov.name);
                form_lbl.append(" API ");
                form_lbl.append(kui::tr(ui, "key", "密钥"));
            } else {
                form_lbl.append(kui::tr(ui, "New ", "新 "));
                form_lbl.append(prov.name);
                form_lbl.append(" ");
                form_lbl.append(kui::tr(ui, "key", "密钥"));
            }

            var helper_buf: u8[..128] = [];
            if pending {
                helper_buf.append(kui::tr(ui, "Testing connection…", "正在测试连接…"));
            } else if form_open_here && cp.form.has_error {
                helper_buf.append(kui::tr(ui, cp.form.error_en, cp.form.error_zh));
            } else if has_live_err {
                helper_buf.append(live_err_buf);
            } else if is_unset {
                if host.len > 0 {
                    helper_buf.append(kui::tr(ui, "Create a key at ", "创建密钥："));
                    helper_buf.append(host);
                } else {
                    helper_buf.append(kui::tr(ui, "Paste a provider key.", "请粘贴提供商密钥。"));
                }
            } else {
                helper_buf.append(kui::tr(ui, "Keeps the current key until verified: ", "验证通过前保留原密钥："));
                helper_buf.append(prov.masked);
            }

            let save_lbl = if pending {
                kui::tr(ui, "Testing…", "验证中…")
            } else if is_unset {
                kui::tr(ui, "Save key", "保存密钥")
            } else {
                kui::tr(ui, "Rotate", "更换")
            };

            let cancel_id = kui_ui::eid_index(cancel_ns, ri);
            let test_id = kui_ui::eid_index(test_ns, ri);
            let sample_id = kui_ui::eid_index(sample_ns, ri);

            let input_el = kui_ui::div(ui)
                .w_full()
                .min_w(0.0)
                .h(36.0)
                .px_pad(8.0)
                .rounded(r)
                .bg(p.panel)
                .border_1()
                .border_color(if any_err { p.danger } else { p.line })
                .flex_row()
                .items_center()
                .child(kui::input_line(ui, cp.editor, cp.editor.placeholder, 13.0, 20.0, p.ink, p.faint, p.bright.opacity(0.18)));

            let btns_el = kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_end()
                .gap(6.0)
                .child(kui::ops_text_action(ui, cancel_id, kui::tr(ui, "Cancel", "取消"), false))
                .child(kui::ops_text_action(ui, test_id, save_lbl, true));

            let editors_el = if small {
                kui_ui::div(ui).w_full().flex_col().gap(6.0).child(input_el).child(btns_el)
            } else {
                kui_ui::div(ui).w_full().flex_row().items_center().gap(8.0)
                    .child(kui_ui::div(ui).flex_1().min_w(0.0).child(input_el))
                    .child(btns_el)
            };

            var info = kui_ui::div(ui)
                .id_u64(fbid)
                .w_full()
                .flex_none()
                .pt(10.0)
                .flex_col()
                .gap(6.0)
                .child(kui_ui::text_el(ui, form_lbl).text_size(12.0).font_medium().text_color(p.ink))
                .child(editors_el)
                .child(kui::ops_note(ui, helper_buf).when(any_err) { it.text_color(p.danger) });

            if cp.demo_mode {
                let samp_lbl = kui::tr(ui, "Use sample key", "使用示例密钥");
                info = info.child(
                    kui_ui::div(ui).flex_row().child(
                        kui::ops_text_action(ui, sample_id, samp_lbl, false).h(24.0).px_pad(2.0)
                    )
                );
            }

            var fold_shell = kui_ui::div(ui)
                .w_full()
                .flex_none()
                .opacity(fold_a)
                .child(info);
            if fold_a < 0.999 {
                fold_shell = fold_shell.h(saved_h * fold_a).overflow_hidden();
            }
            row_wrap = row_wrap.child(fold_shell);
        }

        list = list.child(row_wrap);
        ri += 1;
    }

    if need_raf { ui.request_animation_frame(); }

    let footer_txt = if cp.has_notice {
        kui::tr(ui, cp.notice_en, cp.notice_zh)
    } else if cp.demo_mode {
        kui::tr(ui, "Demo keys stay in memory. Nothing is sent or logged.", "示例密钥仅存于内存，不会发送或记录。")
    } else {
        kui::tr(ui, "Key storage and validation are managed by your host.", "密钥由宿主保管并验证。")
    };

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(cp.max_width)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .flex_col()
        .child(head)
        .child(list)
        .child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(18.0)
                .py_pad(10.0)
                .border_t_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(kui::glyph_icon(ui, kui::Glyph.Lock, 14.0, p.faint))
                .child(
                    kui::ops_note(ui, footer_txt)
                        .id_u64(kui_ui::eid_child(base, "credential-notice"))
                        .role(kgpui::Role.Status)
                )
        )
}

// --- Session-Isolated Preview Demo (previews[16] + begin_demo) ---

struct KeysDemoState {
    cp: CredentialPanel = CredentialPanel {},
    secrets: (u8[..128])[5] = [[], [], [], [], []],
    pending_test_ticket: u64 = 0,
    pending_test_idx: i64 = -1,
    pending_test_secret: u8[..128] = [],
    pending_test_at: f64 = 0.0,
    pending_retest_tickets: u64[5] = [0; 5],
    pending_retest_at: f64[5] = [0.0; 5],
}

var demo_previews: KeysDemoState[16] = [KeysDemoState {}; 16];

let DEMO_KEYS: (const u8[:])[16] = [
    "demo:provider-keys:0", "demo:provider-keys:1", "demo:provider-keys:2", "demo:provider-keys:3",
    "demo:provider-keys:4", "demo:provider-keys:5", "demo:provider-keys:6", "demo:provider-keys:7",
    "demo:provider-keys:8", "demo:provider-keys:9", "demo:provider-keys:10", "demo:provider-keys:11",
    "demo:provider-keys:12", "demo:provider-keys:13", "demo:provider-keys:14", "demo:provider-keys:15",
];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let ds .= demo_previews[slot];
    if ui.begin_demo(DEMO_KEYS[slot]) {
        let providers: Provider[5] = [
            Provider { id: "anthropic", name: "Anthropic", prefix: "sk-ant-", masked: copy48("sk-ant-••••4f2a"), last_used_en: "Used 2 min ago", last_used_zh: "2 分钟前使用", valid: true },
            Provider { id: "openai", name: "OpenAI", prefix: "sk-proj-", masked: copy48("sk-proj-••••9c1e"), last_used_en: "Used 14 min ago", last_used_zh: "14 分钟前使用", valid: true },
            Provider { id: "google", name: "Google AI", prefix: "AIza", masked: copy48("AIza••••Qk7w"), last_used_en: "Used yesterday", last_used_zh: "昨天使用", valid: true },
            Provider { id: "mistral", name: "Mistral", prefix: "", masked: copy48("••••h7Qd"), last_used_en: "Rejected 3 days ago", last_used_zh: "3 天前被拒绝", valid: false },
            Provider { id: "xai", name: "xAI", prefix: "xai-", masked: [], last_used_en: "", last_used_zh: "", valid: false },
        ];
        ds.cp = new("provider-keys").with_max_width(522.0).with_demo_inputs();
        ds.cp.providers.resize(5, Provider {});
        var pi: i64 = 0;
        while pi < 5 {
            ds.cp.providers[pi] = providers[pi];
            pi += 1;
        }
        ds.secrets[0] = copy128("sk-ant-sample-workspace-4f2a");
        ds.secrets[1] = copy128("sk-proj-sample-workspace-9c1e");
        ds.secrets[2] = copy128("AIzasample-workspace-Qk7w");
        ds.secrets[3] = copy128("sample-workspace-h7Qd");
        ds.secrets[4] = [];
        ds.pending_test_ticket = 0;
        ds.pending_test_idx = -1;
        ds.pending_test_secret.resize(0);
        ds.pending_test_at = 0.0;
        var ri: i64 = 0;
        while ri < 5 { ds.pending_retest_tickets[ri] = 0; ds.pending_retest_at[ri] = 0.0; ri += 1; }
    }

    let now = kui_ui::now_secs();

    // Resolve due demo test / retest timers (650ms)
    if ds.pending_test_ticket != 0 {
        if now >= ds.pending_test_at {
            let tkt = ds.pending_test_ticket;
            let idx = ds.pending_test_idx;
            let sec = ds.pending_test_secret;
            ds.pending_test_ticket = 0;
            if ds.cp.awaiting(tkt) && idx >= 0 && idx < 5 {
                let ok = !ends_with_invalid(sec);
                if ok {
                    ds.secrets[idx] = sec;
                    let msk = make_masked(ds.cp.providers[idx].prefix, sec);
                    ds.cp.tested(ui, tkt, true, msk);
                } else {
                    ds.cp.tested(ui, tkt, false, "");
                }
            }
        } else {
            ui.request_animation_frame();
        }
    }

    var j: i64 = 0;
    while j < 5 {
        if ds.pending_retest_tickets[j] != 0 {
            if now >= ds.pending_retest_at[j] {
                let tkt = ds.pending_retest_tickets[j];
                ds.pending_retest_tickets[j] = 0;
                // Exact upstream rule: only the original broken Mistral key fails retest!
                let ok = ds.secrets[j].len > 0 && ds.secrets[j] != "sample-workspace-h7Qd";
                ds.cp.retested(ui, tkt, ok);
            } else {
                ui.request_animation_frame();
            }
        }
        j += 1;
    }

    let el = ds.cp.render(ui);

    // Handle emitted KeyAction / RetestKey
    match ds.cp.last_action.kind {
        Test => {
            ds.pending_test_ticket = ds.cp.last_action.ticket;
            ds.pending_test_idx = ds.cp.last_action.provider_idx;
            ds.pending_test_secret = ds.cp.last_action.secret;
            ds.pending_test_at = now + 0.65;
            ui.request_animation_frame();
        },
        Reveal => {
            let idx = ds.cp.last_action.provider_idx;
            if idx >= 0 && idx < 5 {
                ds.cp.revealed(ui, ds.cp.last_action.ticket, idx, ds.secrets[idx]);
            }
        },
        Copy => {
            let idx = ds.cp.last_action.provider_idx;
            if idx >= 0 && idx < 5 {
                let ok = kui::clipboard_write(ui, ds.secrets[idx]);
                ds.cp.copy_finished(ui, idx, ok);
            }
        },
        Remove => {
            let idx = ds.cp.last_action.provider_idx;
            if idx >= 0 && idx < 5 {
                ds.secrets[idx].resize(0);
            }
        },
        _ => {},
    }

    if ds.cp.last_retest.active {
        let idx = ds.cp.last_retest.provider_idx;
        if idx >= 0 && idx < 5 {
            ds.pending_retest_tickets[idx] = ds.cp.last_retest.ticket;
            ds.pending_retest_at[idx] = now + 0.65;
            ui.request_animation_frame();
        }
    }

    el
}
