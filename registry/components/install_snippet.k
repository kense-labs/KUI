// InstallSnippet — Host-driven multi-framework onboarding snippets with sliding framework tabs,
// package manager switcher, host-gated key generation & step confirmation, reserved line heights,
// clipboard copy feedback, and full keyboard/ARIA accessibility.
// Exact 1:1 pure-K port of KUI registry/src/components/install_snippet.rs
// and apps/story/src/extra_story/install_snippet.rs.

namespace kui_install_snippet;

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
import primitives.glyph;
import primitives.clipboard;

struct InstallCommand {
    manager: u8[..48] = [],
    text: u8[..384] = [],
}

struct InstallStep {
    id: u8[..48] = [],
    title: u8[..96] = [],
    description: u8[..160] = [],
    filename: u8[..64] = [],
    snippets: InstallCommand[..6] = [],
    generate_key: bool = false,
}

struct InstallFramework {
    id: u8[..48] = [],
    label: u8[..48] = [],
    steps: InstallStep[..6] = [],
}

struct DonePair {
    fw: i64 = 0,
    step: i64 = 0,
}

enum InstallSnippetEventKind {
    None,
    KeyRequested,
    KeyCancelled,
    CopyFinished,
    ConfirmCancelled,
    ConfirmRequested,
}

struct InstallSnippetEvent {
    kind: InstallSnippetEventKind = InstallSnippetEventKind.None,
    id: u64 = 0,
    framework: u8[..48] = [],
    step: u8[..48] = [],
    success: bool = false,
}

struct InstallSnippet {
    frameworks: InstallFramework[..6] = [],
    has_title: bool = false,
    title: u8[..96] = [],
    description: u8[..160] = [],
    has_version: bool = false,
    version: u8[..32] = [],
    key_placeholder: u8[..64] = [],
    provided_key: bool = false,
    confirm_steps: bool = false,
    selected: i64 = 0,
    manager: i64 = 0,
    framework_marker: kui_ui::Slide = kui_ui::Slide {},
    sequence: u64 = 0,
    has_active_key: bool = false,
    active_key_id: u64 = 0,
    active_key_fw: i64 = 0,
    active_key_step: i64 = 0,
    has_active_confirm: bool = false,
    active_confirm_id: u64 = 0,
    active_confirm_fw: i64 = 0,
    active_confirm_step: i64 = 0,
    done: DonePair[..48] = [],
    has_key: bool = false,
    api_key: u8[..64] = [],
    error: u8[..160] = [],
    has_copied: bool = false,
    copied_step: i64 = -1,
    copied_ok: bool = true,
    copied_at: f64 = 0.0,
    copy_epoch: u64 = 0,
    last_event: InstallSnippetEvent = InstallSnippetEvent {},
    // Demo-only driver state
    demo_zh: bool = false,
    demo_key_id: u64 = 0,
    demo_key_at: f64 = 0.0,
}

fn cpy32(dst: u8[..32]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 32) { dst.push(s[i]); i += 1; } }
fn cpy48(dst: u8[..48]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 48) { dst.push(s[i]); i += 1; } }
fn cpy64(dst: u8[..64]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 64) { dst.push(s[i]); i += 1; } }
fn cpy96(dst: u8[..96]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 96) { dst.push(s[i]); i += 1; } }
fn cpy160(dst: u8[..160]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 160) { dst.push(s[i]); i += 1; } }
fn cpy384(dst: u8[..384]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; while i < min(s.len, 384) { dst.push(s[i]); i += 1; } }

fn install_command_new(manager: const u8[:], text: const u8[:]) -> InstallCommand {
    var c = InstallCommand {};
    cpy48(c.manager, manager);
    cpy384(c.text, text);
    c
}

fn install_step_new(id: const u8[:], title: const u8[:], snippets: const InstallCommand[:]) -> InstallStep {
    var s = InstallStep { generate_key: false, .. };
    cpy48(s.id, id);
    cpy96(s.title, title);
    s.snippets.resize(snippets.len, InstallCommand {});
    var i: i64 = 0;
    while i < snippets.len { s.snippets[i] = snippets[i]; i += 1; }
    s
}

fn with_step_description(s: InstallStep, desc: const u8[:]) -> InstallStep {
    var out = s;
    cpy160(out.description, desc);
    out
}

fn with_filename(s: InstallStep, filename: const u8[:]) -> InstallStep {
    var out = s;
    cpy64(out.filename, filename);
    out
}

fn with_generate_key(s: InstallStep, yes: bool) -> InstallStep {
    InstallStep { generate_key: yes, ..s }
}

fn install_framework_new(id: const u8[:], label: const u8[:], steps: const InstallStep[:]) -> InstallFramework {
    var fw = InstallFramework {};
    cpy48(fw.id, id);
    cpy48(fw.label, label);
    fw.steps.resize(steps.len, InstallStep {});
    var i: i64 = 0;
    while i < steps.len {
        fw.steps[i] = steps[i];
        fw.steps[i].snippets.resize(steps[i].snippets.len, InstallCommand {});
        var j: i64 = 0;
        while j < steps[i].snippets.len {
            fw.steps[i].snippets[j] = steps[i].snippets[j];
            j += 1;
        }
        i += 1;
    }
    fw
}

fn clone_frameworks(src: const InstallFramework[:]) -> InstallFramework[..6] {
    var out: InstallFramework[..6] = [];
    let n = min(src.len, 6);
    out.resize(n, InstallFramework {});
    var i: i64 = 0;
    while i < n {
        out[i] = install_framework_new(src[i].id, src[i].label, src[i].steps);
        i += 1;
    }
    out
}

fn new(frameworks: const InstallFramework[:]) -> InstallSnippet {
    var st = InstallSnippet {
        selected: 0,
        manager: 0,
        framework_marker: kui_ui::slide_new(0.0),
        ..
    };
    cpy64(st.key_placeholder, "YOUR_API_KEY");
    st.frameworks = clone_frameworks(frameworks);
    st
}

fn with_title(st: InstallSnippet, title: const u8[:]) -> InstallSnippet {
    var out = st;
    out.has_title = title.len > 0;
    cpy96(out.title, title);
    out
}

fn with_description(st: InstallSnippet, desc: const u8[:]) -> InstallSnippet {
    var out = st;
    cpy160(out.description, desc);
    out
}

fn with_version(st: InstallSnippet, version: const u8[:]) -> InstallSnippet {
    var out = st;
    out.has_version = version.len > 0;
    cpy32(out.version, version);
    out
}

fn with_key_placeholder(st: InstallSnippet, ph: const u8[:]) -> InstallSnippet {
    var out = st;
    cpy64(out.key_placeholder, ph);
    out
}

fn with_api_key(st: InstallSnippet, key: const u8[:]) -> InstallSnippet {
    var out = st;
    out.provided_key = key.len > 0;
    out.has_key = key.len > 0;
    cpy64(out.api_key, key);
    out
}

fn with_step_confirmation(st: InstallSnippet, enabled: bool) -> InstallSnippet {
    InstallSnippet { confirm_steps: enabled, ..st }
}

fn active_key(st: const InstallSnippet&) -> u64, bool {
    if st.has_active_key { return st.active_key_id, true; }
    return 0, false;
}

fn active_confirm(st: const InstallSnippet&) -> u64, bool {
    if st.has_active_confirm { return st.active_confirm_id, true; }
    return 0, false;
}

fn is_done(st: const InstallSnippet&, fw: i64, step: i64) -> bool {
    var i: i64 = 0;
    while i < st.done.len {
        if st.done[i].fw == fw && st.done[i].step == step { return true; }
        i += 1;
    }
    false
}

fn mark_done(st: InstallSnippet&, fw: i64, step: i64) {
    if !is_done(st, fw, step) {
        st.done.push(DonePair { fw: fw, step: step });
    }
}

fn next_seq(st: InstallSnippet&) -> u64 {
    st.sequence += 1;
    if st.sequence == 0 { st.sequence = 1; }
    st.sequence
}

fn cancel_key(st: InstallSnippet&) {
    if st.has_active_key {
        let id = st.active_key_id;
        st.has_active_key = false;
        st.active_key_id = 0;
        st.last_event = InstallSnippetEvent { kind: InstallSnippetEventKind.KeyCancelled, id: id, .. };
    }
}

fn cancel_confirmation(st: InstallSnippet&) {
    if st.has_active_confirm {
        let id = st.active_confirm_id;
        st.has_active_confirm = false;
        st.active_confirm_id = 0;
        st.last_event = InstallSnippetEvent { kind: InstallSnippetEventKind.ConfirmCancelled, id: id, .. };
    }
}

fn select_framework(st: InstallSnippet&, index: i64, rm: bool = false) -> bool {
    if index < 0 || index >= st.frameworks.len || index == st.selected { return false; }
    cancel_key(st);
    cancel_confirmation(st);
    st.selected = index;
    st.framework_marker.duration(index, 0.24, rm);
    let mc = if st.frameworks[index].steps.len > 0 { st.frameworks[index].steps[0].snippets.len } else { 0 };
    if st.manager >= mc { st.manager = max(0, mc - 1); }
    st.error.resize(0);
    st.has_copied = false;
    st.copy_epoch += 1;
    true
}

fn select_manager(st: InstallSnippet&, index: i64) -> bool {
    if st.selected < 0 || st.selected >= st.frameworks.len { return false; }
    let cnt = if st.frameworks[st.selected].steps.len > 0 { st.frameworks[st.selected].steps[0].snippets.len } else { 0 };
    if index < 0 || index >= cnt || index == st.manager { return false; }
    st.manager = index;
    st.has_copied = false;
    st.copy_epoch += 1;
    true
}

fn snippet(st: const InstallSnippet&, step_idx: i64, out: u8[..384]&) -> bool {
    out.resize(0);
    if st.selected < 0 || st.selected >= st.frameworks.len { return false; }
    if step_idx < 0 || step_idx >= st.frameworks[st.selected].steps.len { return false; }
    let step = st.frameworks[st.selected].steps[step_idx];
    if step.snippets.len == 0 { return false; }
    let mi = if st.manager >= 0 && st.manager < step.snippets.len { st.manager } else { 0 };
    let raw = step.snippets[mi].text;
    let key_val: const u8[:] = if st.has_key { st.api_key } else { st.key_placeholder };
    let needle = "{{API_KEY}}";
    var i: i64 = 0;
    while i < raw.len && out.len < 384 {
        if i + needle.len <= raw.len && raw[i..(i + needle.len)] == needle {
            var k: i64 = 0;
            while k < key_val.len && out.len < 384 { out.push(key_val[k]); k += 1; }
            i += needle.len;
        } else {
            out.push(raw[i]);
            i += 1;
        }
    }
    true
}

fn request_key(st: InstallSnippet&, step_idx: i64) -> bool {
    if st.selected < 0 || st.selected >= st.frameworks.len { return false; }
    if step_idx < 0 || step_idx >= st.frameworks[st.selected].steps.len { return false; }
    let item = st.frameworks[st.selected].steps[step_idx];
    if !item.generate_key || st.has_active_key || st.provided_key { return false; }
    let id = next_seq(st);
    st.has_active_key = true;
    st.active_key_id = id;
    st.active_key_fw = st.selected;
    st.active_key_step = step_idx;
    st.error.resize(0);
    var ev = InstallSnippetEvent { kind: InstallSnippetEventKind.KeyRequested, id: id, .. };
    cpy48(ev.framework, st.frameworks[st.selected].id);
    cpy48(ev.step, item.id);
    st.last_event = ev;
    true
}

fn fail_key(st: InstallSnippet&, id: u64, msg: const u8[:]) -> bool {
    if !st.has_active_key || st.active_key_id != id { return false; }
    st.has_active_key = false;
    st.active_key_id = 0;
    cpy160(st.error, msg);
    true
}

fn finish_key(st: InstallSnippet&, id: u64, val: const u8[:]) -> bool {
    if !st.has_active_key || st.active_key_id != id || st.active_key_fw != st.selected { return false; }
    if val.len == 0 { return fail_key(st, id, "Empty key"); }
    let fw = st.active_key_fw;
    let step = st.active_key_step;
    st.has_active_key = false;
    st.active_key_id = 0;
    st.has_key = true;
    cpy64(st.api_key, val);
    if !st.confirm_steps { mark_done(st, fw, step); }
    st.error.resize(0);
    st.has_copied = false;
    st.copy_epoch += 1;
    true
}

fn request_confirmation(st: InstallSnippet&, step_idx: i64) -> bool {
    if st.selected < 0 || st.selected >= st.frameworks.len { return false; }
    if step_idx < 0 || step_idx >= st.frameworks[st.selected].steps.len { return false; }
    if st.has_active_confirm || is_done(st, st.selected, step_idx) { return false; }
    let id = next_seq(st);
    st.has_active_confirm = true;
    st.active_confirm_id = id;
    st.active_confirm_fw = st.selected;
    st.active_confirm_step = step_idx;
    st.error.resize(0);
    var ev = InstallSnippetEvent { kind: InstallSnippetEventKind.ConfirmRequested, id: id, .. };
    cpy48(ev.framework, st.frameworks[st.selected].id);
    cpy48(ev.step, st.frameworks[st.selected].steps[step_idx].id);
    st.last_event = ev;
    true
}

fn confirm_step(st: InstallSnippet&, id: u64, success: bool, msg: const u8[:]) -> bool {
    if !st.has_active_confirm || st.active_confirm_id != id { return false; }
    let fw = st.active_confirm_fw;
    let step = st.active_confirm_step;
    st.has_active_confirm = false;
    st.active_confirm_id = 0;
    if success {
        mark_done(st, fw, step);
        st.error.resize(0);
    } else {
        cpy160(st.error, msg);
    }
    true
}

fn copy_step(st: InstallSnippet&, step_idx: i64, ui: kui_ui::Ui&, now: f64) -> bool {
    var snip: u8[..384] = [];
    if !snippet(st, step_idx, snip) { return false; }
    st.copy_epoch += 1;
    let ok = kui::clipboard_write(ui, snip);
    st.has_copied = true;
    st.copied_step = step_idx;
    st.copied_ok = ok;
    st.copied_at = now;
    if ok && !st.confirm_steps {
        mark_done(st, st.selected, step_idx);
    }
    var ev = InstallSnippetEvent { kind: InstallSnippetEventKind.CopyFinished, success: ok, .. };
    cpy48(ev.framework, st.frameworks[st.selected].id);
    cpy48(ev.step, st.frameworks[st.selected].steps[step_idx].id);
    st.last_event = ev;
    ok
}

fn count_lines(text: const u8[:]) -> i64 {
    if text.len == 0 { return 1; }
    var lines: i64 = 1;
    var i: i64 = 0;
    while i < text.len {
        if text[i] == 10 { lines += 1; }
        i += 1;
    }
    lines
}

fn reserved_lines_for_step(st: const InstallSnippet&, step_idx: i64) -> i64 {
    var mx: i64 = 1;
    var fi: i64 = 0;
    while fi < st.frameworks.len {
        if step_idx < st.frameworks[fi].steps.len {
            var mi: i64 = 0;
            while mi < st.frameworks[fi].steps[step_idx].snippets.len {
                let lc = count_lines(st.frameworks[fi].steps[step_idx].snippets[mi].text);
                if lc > mx { mx = lc; }
                mi += 1;
            }
        }
        fi += 1;
    }
    mx
}

fn framework_icon(id: const u8[:]) -> kui::Glyph, bool {
    if id == "desktop" { return kui::Glyph.Monitor, true; }
    if id == "web" { return kui::Glyph.Globe, true; }
    if id == "library" { return kui::Glyph.Book, true; }
    if id == "cli" { return kui::Glyph.Arrow, true; }
    return kui::Glyph.Arrow, false;
}

fn render(st: InstallSnippet&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let now = kui_ui::now_secs();
    let rm = kui::disabled_motion() || ui.reduced_motion;

    let fw_bar_id = kui_ui::eid_hash("install-frameworks");
    let fw_base = kui_ui::eid_hash("install-fw");
    let mgr_base = kui_ui::eid_hash("install-mgr");
    let copy_base = kui_ui::eid_hash("install-copy");
    let key_base = kui_ui::eid_hash("install-key");
    let conf_base = kui_ui::eid_hash("install-confirm");

    st.last_event = InstallSnippetEvent {};

    // Clear copy feedback after 1.8s
    if st.has_copied {
        if now - st.copied_at >= 1.8 {
            st.has_copied = false;
        } else {
            ui.request_animation_frame();
        }
    }

    let fw_count = st.frameworks.len;
    if fw_count == 0 {
        return kui_ui::div(ui).id("install-snippet").role(kgpui::Role.Group).w_full().max_w(640.0);
    }
    if st.selected >= fw_count { st.selected = 0; }

    // Framework tab clicks + Left/Right/Home/End keyboard nav
    var fi: i64 = 0;
    while fi < fw_count {
        let fid = kui_ui::eid_index(fw_base, fi);
        if ui.was_clicked(fid) {
            let _ = select_framework(st, fi, rm);
        }
        if ui.is_focused(fid) {
            var nxt: i64 = -1;
            if ui.key_pressed_named("Left") { nxt = (fi + fw_count - 1) % fw_count; }
            else if ui.key_pressed_named("Right") { nxt = (fi + 1) % fw_count; }
            else if ui.key_pressed_named("Home") { nxt = 0; }
            else if ui.key_pressed_named("End") { nxt = fw_count - 1; }
            if nxt >= 0 {
                let _ = select_framework(st, nxt, rm);
                ui.set_focus(kui_ui::eid_index(fw_base, nxt));
                break;
            }
        }
        fi += 1;
    }

    // Manager tab clicks + Left/Right/Home/End keyboard nav (for step 0 when snippets.len > 1)
    let mgr_count = if st.frameworks[st.selected].steps.len > 0 { st.frameworks[st.selected].steps[0].snippets.len } else { 0 };
    if mgr_count > 1 {
        var mi: i64 = 0;
        while mi < mgr_count {
            let mid = kui_ui::eid_index(mgr_base, mi);
            if ui.was_clicked(mid) {
                let _ = select_manager(st, mi);
            }
            if ui.is_focused(mid) {
                var nxt: i64 = -1;
                if ui.key_pressed_named("Left") { nxt = (mi + mgr_count - 1) % mgr_count; }
                else if ui.key_pressed_named("Right") { nxt = (mi + 1) % mgr_count; }
                else if ui.key_pressed_named("Home") { nxt = 0; }
                else if ui.key_pressed_named("End") { nxt = mgr_count - 1; }
                if nxt >= 0 {
                    let _ = select_manager(st, nxt);
                    ui.set_focus(kui_ui::eid_index(mgr_base, nxt));
                    break;
                }
            }
            mi += 1;
        }
    }

    // Step button interactions (Copy, Generate key, Confirm step)
    let step_count = st.frameworks[st.selected].steps.len;
    var si: i64 = 0;
    while si < step_count {
        if ui.was_clicked(kui_ui::eid_index(copy_base, si)) {
            let _ = copy_step(st, si, ui, now);
        }
        if st.frameworks[st.selected].steps[si].generate_key && !st.provided_key {
            if ui.was_clicked(kui_ui::eid_index(key_base, si)) {
                let pending_here = st.has_active_key && st.active_key_fw == st.selected && st.active_key_step == si;
                if pending_here { cancel_key(st); } else { let _ = request_key(st, si); }
            }
        }
        if st.confirm_steps && !is_done(st, st.selected, si) {
            if ui.was_clicked(kui_ui::eid_index(conf_base, si)) {
                let conf_here = st.has_active_confirm && st.active_confirm_fw == st.selected && st.active_confirm_step == si;
                if conf_here { cancel_confirmation(st); }
                else if !st.has_active_confirm { let _ = request_confirmation(st, si); }
            }
        }
        si += 1;
    }

    let m_val, m_moving = st.framework_marker.value(rm);
    if m_moving { ui.request_animation_frame(); }

    // Measure tab bar width -> compact = tab_w > 0 && tab_w < 380
    let measured_tw = ui.bounds_of(fw_bar_id).size.width;
    let max_tw: f32 = max(160.0, ui.viewport_w - 32.0);
    let tabs_w: f32 = if measured_tw > 40.0 {
        min(measured_tw, max_tw)
    } else {
        min(472.0, max(220.0, ui.viewport_w - 64.0))
    };
    let compact = tabs_w < 380.0;
    let cell_w: f32 = max(20.0, (tabs_w - 6.0 - 2.0 * (fw_count - 1)) / fw_count);

    // Framework tab bar with sliding marker pill
    var tabs = kui_ui::div(ui)
        .id_u64(fw_bar_id)
        .role(kgpui::Role.TabList)
        .aria_label(kui::tr(ui, "Frameworks", "框架"))
        .w_full()
        .relative()
        .p(3.0)
        .rounded(rad)
        .bg(p.stage)
        .flex_row()
        .items_center()
        .gap(2.0)
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(3.0)
                .left(3.0 + m_val * (cell_w + 2.0))
                .w(cell_w)
                .h(34.0)
                .rounded(rad)
                .bg(p.panel)
                .border_1()
                .border_color(p.line)
        );

    fi = 0;
    while fi < fw_count {
        let fid = kui_ui::eid_index(fw_base, fi);
        let sel = st.selected == fi;
        let fgl, has_fgl = framework_icon(st.frameworks[fi].id);
        var tbtn = kui_ui::div(ui)
            .id_u64(fid)
            .role(kgpui::Role.Tab)
            .aria_label(st.frameworks[fi].label)
            .selected(sel)
            .tab_index(if sel { 0 } else { -1 })
            .flex_1()
            .min_w(0.0)
            .h(34.0)
            .px_pad(4.0)
            .rounded(rad)
            .flex_row()
            .items_center()
            .justify_center()
            .gap(6.0)
            .cursor_pointer()
            .focus_ring(p.focus);
        if !compact && has_fgl {
            tbtn = tbtn.child(kui::glyph_icon(ui, fgl, 14.0, p.secondary));
        }
        tbtn = tbtn.child(kui_ui::text_el(ui, st.frameworks[fi].label).text_size(13.0).font_medium().text_color(if sel { p.ink } else { p.secondary }).whitespace_nowrap().truncate());
        tabs = tabs.child(tbtn);
        fi += 1;
    }

    // Steps list (gap 24)
    var step_list = kui_ui::div(ui)
        .id("install-steps")
        .role(kgpui::Role.List)
        .w_full()
        .flex_col()
        .gap(24.0);

    si = 0;
    while si < step_count {
        let step = st.frameworks[st.selected].steps[si];
        let done = is_done(st, st.selected, si);
        var snip_buf: u8[..384] = [];
        let _ = snippet(st, si, snip_buf);

        // Icon-only copy button (h 30, px 7, 14px p.secondary)
        let is_copied_ok = st.has_copied && st.copied_step == si && st.copied_ok;
        let is_copied_err = st.has_copied && st.copied_step == si && !st.copied_ok;
        let copy_aria = if is_copied_ok { kui::tr(ui, "Copied", "已复制") }
            else if is_copied_err { kui::tr(ui, "Copy failed; retry", "复制失败，重试") }
            else { kui::tr(ui, "Copy", "复制") };
        let copy_gl = if is_copied_ok { kui::Glyph.Check } else if is_copied_err { kui::Glyph.Alert } else { kui::Glyph.Copy };
        let copy_btn = kui_ui::div(ui)
            .id_u64(kui_ui::eid_index(copy_base, si))
            .role(kgpui::Role.Button)
            .aria_label(copy_aria)
            .tab_index(0)
            .h(30.0)
            .px_pad(7.0)
            .rounded(rad)
            .hover_bg(p.hover)
            .flex_row()
            .items_center()
            .justify_center()
            .cursor_pointer()
            .focus_ring(p.focus)
            .flex_none()
            .child(kui::glyph_icon(ui, copy_gl, 14.0, p.secondary));

        // Step header row (wraps on compact)
        var title_col = kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(2.0)
            .child(kui_ui::text_el(ui, step.title).text_size(14.0).font_medium().text_color(p.ink));
        if step.description.len > 0 {
            title_col = title_col.child(kui_ui::text_el(ui, step.description).text_size(13.0).text_color(p.secondary));
        }

        var step_hdr = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .when(compact) { it.flex_wrap() }
            .items_center()
            .justify_between()
            .gap(8.0)
            .child(title_col);

        var step_btns = kui_ui::div(ui).flex_row().flex_wrap().items_center().gap(6.0).flex_none();
        if step.generate_key && !st.provided_key {
            let pending_here = st.has_active_key && st.active_key_fw == st.selected && st.active_key_step == si;
            let klbl = if pending_here { kui::tr(ui, "Cancel", "取消") }
                else if st.error.len > 0 { kui::tr(ui, "Try again", "重试") }
                else if st.has_key { kui::tr(ui, "Generate another key", "重新生成密钥") }
                else { kui::tr(ui, "Generate key", "生成密钥") };
            step_btns = step_btns.child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_index(key_base, si))
                    .role(kgpui::Role.Button)
                    .aria_label(klbl)
                    .tab_index(0)
                    .h(32.0)
                    .px_pad(8.0)
                    .rounded(rad)
                    .bg(if pending_here { p.panel } else { p.bright })
                    .hover_bg(if pending_here { p.hover } else { kui::primary_hover(p, 0.12) })
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .flex_none()
                    .child(kui_ui::text_el(ui, klbl).text_size(13.0).font_medium().text_color(if pending_here { p.ink } else { p.inverse }).whitespace_nowrap())
            );
        }

        if st.confirm_steps && !done {
            let conf_here = st.has_active_confirm && st.active_confirm_fw == st.selected && st.active_confirm_step == si;
            let conf_other = st.has_active_confirm && !conf_here;
            let clbl = if conf_here { kui::tr(ui, "Cancel confirmation", "取消确认") }
                else { kui::tr(ui, "Confirm step", "确认步骤") };
            step_btns = step_btns.child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_index(conf_base, si))
                    .role(kgpui::Role.Button)
                    .aria_label(clbl)
                    .tab_index(if conf_other { -1 } else { 0 })
                    .h(32.0)
                    .px_pad(8.0)
                    .rounded(rad)
                    .bg(p.panel)
                    .when(!conf_other) { it.hover_bg(p.hover).cursor_pointer().focus_ring(p.focus) }
                    .when(conf_other) { it.opacity(0.5) }
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .flex_none()
                    .child(kui_ui::text_el(ui, clbl).text_size(13.0).font_medium().text_color(p.ink).whitespace_nowrap())
            );
        }
        step_hdr = step_hdr.child(step_btns);

        // Code box top bar (manager tabs h 30, or filename; single-manager step 0 shows only Copy)
        var top_bar = kui_ui::div(ui)
            .w_full()
            .min_h(34.0)
            .px_pad(8.0)
            .py_pad(3.0)
            .border_b_1()
            .border_color(p.line)
            .flex_row()
            .items_center()
            .justify_between()
            .gap(6.0);

        if si == 0 && step.snippets.len > 1 {
            var mgr_row = kui_ui::div(ui)
                .id("install-managers")
                .role(kgpui::Role.TabList)
                .flex_row()
                .items_center()
                .gap(4.0);
            var mi: i64 = 0;
            while mi < step.snippets.len {
                let active_m = st.manager == mi;
                mgr_row = mgr_row.child(
                    kui_ui::div(ui)
                        .id_u64(kui_ui::eid_index(mgr_base, mi))
                        .role(kgpui::Role.Tab)
                        .aria_label(step.snippets[mi].manager)
                        .selected(active_m)
                        .tab_index(if active_m { 0 } else { -1 })
                        .h(30.0)
                        .px_pad(8.0)
                        .rounded(rad)
                        .bg(if active_m { p.hover } else { kgpui::transparent_black() })
                        .hover_bg(p.hover)
                        .flex_row()
                        .items_center()
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .flex_none()
                        .child(kui_ui::text_el(ui, step.snippets[mi].manager).text_size(12.0).font_medium().text_color(if active_m { p.ink } else { p.secondary }).whitespace_nowrap())
                );
                mi += 1;
            }
            top_bar = top_bar.child(mgr_row);
        } else if step.filename.len > 0 {
            top_bar = top_bar.child(kui_ui::text_el(ui, step.filename).text_size(12.0).text_color(p.secondary).whitespace_nowrap());
        } else {
            top_bar = top_bar.child(kui_ui::div(ui).w(1.0));
        }
        top_bar = top_bar.child(copy_btn);

        // Reserved line height + horizontal scroll + exact verb highlighting without extra gap
        let res_lines = reserved_lines_for_step(st, si);
        let show_ln = si == 2 && res_lines > 1;
        var code_lines = kui_ui::div(ui)
            .id_u64(kui_ui::eid_index(kui_ui::eid_hash("install-code"), si))
            .w_full()
            .min_h(res_lines * 19.0 + 20.0)
            .overflow_x_scroll()
            .px_pad(10.0)
            .py_pad(10.0)
            .flex_col()
            .gap(0.0);

        var line_start: i64 = 0;
        var line_no: i64 = 1;
        while line_start <= snip_buf.len {
            var line_end = line_start;
            while line_end < snip_buf.len && snip_buf[line_end] != 10 { line_end += 1; }
            let lslice = snip_buf[line_start..line_end];

            var lrow = kui_ui::div(ui).w_full().h(19.0).flex_row().items_center().gap(0.0);
            if show_ln {
                lrow = lrow.child(
                    kui_ui::div(ui).w(18.0).mr(8.0).flex_row().justify_end().flex_none()
                        .child(kui_ui::text_el(ui, str(line_no)).text_size(12.0).line_height(19.0).font_mono().text_color(p.faint).whitespace_nowrap())
                );
            }
            if si == 0 && lslice.len > 0 {
                var verb_end: i64 = 0;
                while verb_end < lslice.len && lslice[verb_end] != ' ' { verb_end += 1; }
                let verb = lslice[0..verb_end];
                let rest = lslice[verb_end..lslice.len];
                lrow = lrow.child(kui_ui::text_el(ui, verb).text_size(13.0).line_height(19.0).font_mono().text_color(p.bright).whitespace_nowrap());
                if rest.len > 0 {
                    lrow = lrow.child(kui_ui::text_el(ui, rest).text_size(13.0).line_height(19.0).font_mono().text_color(p.ink).whitespace_nowrap());
                }
            } else {
                let disp: const u8[:] = if lslice.len == 0 { " " } else { lslice };
                lrow = lrow.child(kui_ui::text_el(ui, disp).text_size(13.0).line_height(19.0).font_mono().text_color(p.ink).whitespace_nowrap());
            }
            code_lines = code_lines.child(lrow);
            if line_end >= snip_buf.len { break; }
            line_start = line_end + 1;
            line_no += 1;
        }

        let badge = kui_ui::div(ui)
            .size(24.0)
            .rounded_full()
            .border_1()
            .border_color(p.line)
            .bg(if done { p.success.opacity(0.14) } else { p.panel })
            .flex_row()
            .items_center()
            .justify_center()
            .flex_none()
            .child(
                if done {
                    kui::glyph_icon(ui, kui::Glyph.Check, 13.0, p.success)
                } else {
                    kui_ui::text_el(ui, str(si + 1)).text_size(12.0).font_medium().text_color(p.ink).whitespace_nowrap()
                }
            );

        let code_box = kui_ui::div(ui)
            .w_full()
            .rounded(rad)
            .border_1()
            .border_color(p.line)
            .bg(p.stage)
            .flex_col()
            .child(top_bar)
            .child(code_lines);

        step_list = step_list.child(
            kui_ui::div(ui)
                .role(kgpui::Role.ListItem)
                .w_full()
                .flex_row()
                .items_start()
                .gap(10.0)
                .child(badge)
                .child(
                    kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(8.0)
                        .child(step_hdr)
                        .child(code_box)
                )
        );
        si += 1;
    }

    let title_str: const u8[:] = if st.has_title { st.title } else { kui::tr(ui, "Get started", "快速开始") };
    var hdr_left = kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(2.0)
        .child(kui_ui::text_el(ui, title_str).text_size(16.0).font_medium().text_color(p.ink));
    if st.description.len > 0 {
        hdr_left = hdr_left.child(kui_ui::text_el(ui, st.description).text_size(14.0).text_color(p.secondary));
    }
    var hdr = kui_ui::div(ui).w_full().flex_row().items_start().justify_between().gap(10.0).child(hdr_left);
    if !compact && st.has_version {
        hdr = hdr.child(kui_ui::text_el(ui, st.version).text_size(12.0).text_color(p.faint).whitespace_nowrap());
    }

    var card = kui_ui::div(ui)
        .id("install-snippet")
        .role(kgpui::Role.Group)
        .aria_label(title_str)
        .w_full()
        .max_w(640.0)
        .p(if compact { 14.0 } else { 20.0 })
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(16.0)
        .child(hdr)
        .child(tabs);

    if st.error.len > 0 {
        card = card.child(
            kui_ui::div(ui).id("install-error").role(kgpui::Role.Alert).child(
                kui_ui::text_el(ui, st.error).text_size(12.0).text_color(p.danger)
            )
        );
    }

    card.child(kui_ui::div(ui).role(kgpui::Role.TabPanel).w_full().child(step_list))
}

var preview_states: InstallSnippet[>..] = [];

fn demo_make_fw(
    ui: const kui_ui::Ui&,
    id: const u8[:],
    lbl: const u8[:],
    install_cmd: const u8[:],
    has_cli: bool,
    file: const u8[:],
    code_snip: const u8[:],
) -> InstallFramework {
    var cmds0: InstallCommand[>..] = [];
    if has_cli {
        cmds0.push(install_command_new("Cargo", install_cmd));
        cmds0.push(install_command_new("KUI CLI", "kui add button"));
    } else {
        cmds0.push(install_command_new("Terminal", install_cmd));
    }
    var steps: InstallStep[>..] = [];
    steps.push(
        install_step_new("install", kui::tr(ui, "Install", "安装"), cmds0)
            .with_step_description(kui::tr(ui, "Add the dependency to your project.", "把依赖添加到你的项目。"))
    );

    var cmds1: InstallCommand[>..] = [];
    cmds1.push(install_command_new("", "DEMO_API_KEY={{API_KEY}}"));
    steps.push(
        install_step_new("key", kui::tr(ui, "Add a sample key", "添加样例密钥"), cmds1)
            .with_step_description(kui::tr(ui, "The preview creates a sample key locally.", "此预览在本地生成样例密钥。"))
            .with_filename(".env.example")
            .with_generate_key(true)
    );

    var cmds2: InstallCommand[>..] = [];
    cmds2.push(install_command_new("", code_snip));
    steps.push(
        install_step_new("code", kui::tr(ui, "Start building", "开始开发"), cmds2)
            .with_filename(file)
    );

    install_framework_new(id, lbl, steps)
}

fn format_sample_key(seq: u64) -> u8[..64] {
    var out: u8[..64] = [];
    out.append("sample_kui_");
    let d = str(seq);
    var zpad = max(0, 4 - d.len);
    while zpad > 0 { out.push('0'); zpad -= 1; }
    var i: i64 = 0;
    while i < d.len && out.len < 64 { out.push(d[i]); i += 1; }
    out
}

fn build_demo_snippet(ui: const kui_ui::Ui&, is_zh: bool) -> InstallSnippet {
    var fws: InstallFramework[>..] = [];
    fws.push(demo_make_fw(
        ui, "desktop", kui::tr(ui, "Desktop", "桌面"),
        "cargo add kense-kui --rename kui", true,
        "src/main.rs",
        "use kui::components::button::Button;\n\nfn save_button() -> Button {\n    Button::new(\"save\")\n        .primary()\n        .label(\"Save changes\")\n}",
    ));
    fws.push(demo_make_fw(
        ui, "web", kui::tr(ui, "Web", "网页"),
        "rustup target add wasm32-unknown-unknown", false,
        "src/lib.rs",
        "use gpui::App;\n\nfn configure_preview(cx: &mut App) {\n    kui::init(cx);\n}",
    ));
    fws.push(demo_make_fw(
        ui, "library", kui::tr(ui, "Library", "组件库"),
        "cargo add kense-kui --rename kui --no-default-features", true,
        "src/lib.rs",
        "use kui::components::button::Button;\n\nfn cancel_button() -> Button {\n    Button::new(\"cancel\")\n        .secondary()\n        .label(\"Cancel\")\n}",
    ));
    fws.push(demo_make_fw(
        ui, "cli", "CLI",
        "cargo install --path tools/cli", false,
        "Terminal",
        "kui init\nkui add button",
    ));

    var st = new(fws)
        .with_title(kui::tr(ui, "Get started in 30 seconds", "30 秒快速开始"))
        .with_description(kui::tr(ui, "Three steps to your first component.", "三步接入你的第一个组件。"))
        .with_version("v0.1.0")
        .with_key_placeholder("YOUR_SAMPLE_KEY");
    st.demo_zh = is_zh;
    st
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let _slot_idx = ui.preview_slot;
    while preview_states.len <= _slot_idx { preview_states.push(InstallSnippet {}); }
    let g_demo .= preview_states[_slot_idx];
    let now = kui_ui::now_secs();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    if kui_ui::begin_demo(ui, "demo:install_snippet:session") || g_demo.demo_zh != is_zh {
        g_demo = build_demo_snippet(ui, is_zh);
    }

    // Settle simulated 320ms key generation
    if g_demo.demo_key_id > 0 {
        if now - g_demo.demo_key_at >= 0.32 || rm {
            let kid = g_demo.demo_key_id;
            g_demo.demo_key_id = 0;
            let k = format_sample_key(kid);
            let _ = finish_key(g_demo, kid, k);
        } else {
            ui.request_animation_frame();
        }
    }

    let card = render(g_demo, ui);
    if g_demo.last_event.kind == InstallSnippetEventKind.KeyRequested {
        g_demo.demo_key_id = g_demo.last_event.id;
        g_demo.demo_key_at = now;
        ui.request_animation_frame();
    } else if g_demo.last_event.kind == InstallSnippetEventKind.KeyCancelled {
        g_demo.demo_key_id = 0;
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
        .child(kui_ui::div(ui).w_full().max_w(512.0).child(card))
}
