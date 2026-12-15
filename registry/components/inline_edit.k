// InlineEdit — Edit a value in place with validation, optimistic host-driven save,
// and retry recovery.
// Source-to-source pure-K port of KUI registry/src/components/inline_edit.rs
// and apps/story/src/family_story/fields.rs.

namespace kui_inline_edit;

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
import primitives.control;
import primitives.family;
import primitives.editor;
import primitives.glyph;

enum EditPhase {
    Idle,
    Editing,
    Saving,
    Saved,
    Failed,
}

type InlinePhase = EditPhase;

struct SaveRequest {
    revision: u64 = 0,
    submitted: bool = false,
    value: u8[>..] = [],
}

struct InlineEdit {
    id_str: const u8[:] = "inline-edit",
    label: const u8[:] = "",
    multi: bool = false,
    require_non_empty: bool = false,
    empty_error: const u8[:] = "",
    phase: EditPhase = EditPhase.Idle,
    revision: u64 = 0,
    saved_text: u8[..256] = [],
    draft_text: u8[..256] = [],
    message: u8[..256] = [],
    editor: kui::Editor = kui::Editor { id: 0, .. },
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    group_focused: bool = false,
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn copy_buf(s: const u8[:]) -> u8[..256] {
    var out: u8[..256] = [];
    var n = min(s.len, 256);
    while n > 0 && n < s.len && (s[n] & 0xC0) == 0x80 { n -= 1; }
    if n > 0 { out.append(s[0..n]); }
    out
}

fn to_bytes(s: const u8[:]) -> u8[>..] {
    var out: u8[>..] = [];
    if s.len > 0 { out.append(s); }
    out
}

fn is_ws_cp(cp: u32) -> bool {
    cp == 0x20 || (cp >= 0x09 && cp <= 0x0D) || cp == 0x85 || cp == 0xA0
        || cp == 0x1680 || (cp >= 0x2000 && cp <= 0x200A) || cp == 0x2028
        || cp == 0x2029 || cp == 0x202F || cp == 0x205F || cp == 0x3000
}

fn trim_edges(s: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    while lo < s.len {
        let cp, nxt = kui_ui::utf8_next(s, lo);
        if !is_ws_cp(cp) { break; }
        lo = if nxt > lo { nxt } else { lo + 1 };
    }
    var hi: i64 = s.len;
    while hi > lo {
        var prev = hi - 1;
        while prev > lo && (s[prev] & 0xC0) == 0x80 { prev -= 1; }
        let cp, _ = kui_ui::utf8_next(s, prev);
        if !is_ws_cp(cp) { break; }
        hi = prev;
    }
    s[lo..hi]
}

fn collapse_whitespace(s: const u8[:]) -> u8[..256] {
    var out: u8[..256] = [];
    var i: i64 = 0;
    var need_space = false;
    while i < s.len {
        let cp, nxt = kui_ui::utf8_next(s, i);
        let step = if nxt > i { nxt } else { i + 1 };
        if is_ws_cp(cp) {
            if out.len > 0 { need_space = true; }
        } else {
            if need_space {
                if out.len + 1 <= 256 { out.push(' '); }
                need_space = false;
            }
            let seg = s[i..step];
            if out.len + seg.len <= 256 { out.append(seg); }
        }
        i = step;
    }
    out
}

fn count_wrapped_rows(text: const u8[:], width: f32, size: f32) -> f32 {
    if text.len == 0 { return 1.0; }
    var ed = kgpui::Editor { .. };
    var rows: kgpui::TextLine[>..<] = [];
    var edges: f32[>..<] = [];
    if ed.load_text(text) {
        var bi: i64 = 1;
        while bi < ed.boundaries.len {
            let cluster = text[ed.boundaries[bi - 1]..ed.boundaries[bi]];
            edges.push(0.0);
            edges.push(kui_ui::measure_text_width(cluster, size));
            bi += 1;
        }
        if ed.plan_rows(edges, max(40.0, width), rows) {
            return max(1.0, rows.len as f32);
        }
    }
    let tb = kui_ui::measure_text_wrapped(
        text,
        max(40.0, width),
        size,
        21.0,
        kui_ui::FontFamily.Sans,
        kui_ui::FontWeight.Regular,
        false,
    );
    max(1.0, tb.lines as f32)
}

fn nearest_caret_offset(text: const u8[:], local_x: f32, size: f32) -> i64 {
    if local_x <= 0.0 || text.len == 0 { return 0; }
    var best_off: i64 = 0;
    var best_dist: f32 = local_x;
    var cur_x: f32 = 0.0;
    var off: i64 = 0;
    while off < text.len {
        let _, nxt = kui_ui::utf8_next(text, off);
        let step = if nxt > off { nxt } else { off + 1 };
        cur_x += kui_ui::measure_text_width(text[off..step], size);
        let dist = abs(cur_x - local_x);
        if dist <= best_dist {
            best_dist = dist;
            best_off = step;
        }
        off = step;
    }
    best_off
}

fn new(
    id: const u8[:] = "inline-edit",
    label: const u8[:] = "Project name",
    initial: const u8[:] = "Atlas web app",
    multi: bool = false,
) -> InlineEdit {
    let base = kui_ui::eid_hash(id);
    let mode = if multi { kui::InputMode.InlineMulti } else { kui::InputMode.InlineSingle };
    var ed = kui::Editor {
        id: kui_ui::eid_child(base, "editor"),
        mode: mode,
        placeholder: label,
        ..
    };
    ed.set_text(initial);
    InlineEdit {
        id_str: id,
        label: label,
        multi: multi,
        require_non_empty: false,
        empty_error: "",
        phase: EditPhase.Idle,
        revision: 0,
        saved_text: copy_buf(initial),
        draft_text: copy_buf(initial),
        message: [],
        editor: ed,
        clock: kui_ui::phase_clock_new(),
        group_focused: false,
    }
}

fn multiline(ie: InlineEdit) -> InlineEdit {
    var out = ie;
    out.multi = true;
    out.editor.mode = kui::InputMode.InlineMulti;
    out
}

fn require_non_empty(ie: InlineEdit, error_msg: const u8[:]) -> InlineEdit {
    var out = ie;
    out.require_non_empty = true;
    out.empty_error = error_msg;
    out
}

fn saved(ie: const InlineEdit&) -> const u8[:] {
    ie.saved_text
}

fn draft(ie: const InlineEdit&) -> const u8[:] {
    ie.draft_text
}

fn phase(ie: const InlineEdit&) -> EditPhase {
    ie.phase
}

fn message(ie: const InlineEdit&) -> const u8[:] {
    ie.message
}

fn revision(ie: const InlineEdit&) -> u64 {
    ie.revision
}

fn trigger_id(ie: const InlineEdit&) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(ie.id_str), "edit")
}

fn edit_area_id(ie: const InlineEdit&) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(ie.id_str), "edit-area")
}

fn save_button_id(ie: const InlineEdit&) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(ie.id_str), "save")
}

fn cancel_button_id(ie: const InlineEdit&) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(ie.id_str), "cancel")
}

fn retry_button_id(ie: const InlineEdit&) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(ie.id_str), "retry")
}

fn message_id(ie: const InlineEdit&) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(ie.id_str), "message")
}

fn editor_id(ie: const InlineEdit&) -> u64 {
    ie.editor.id
}

fn set_saved(ie: InlineEdit&, v: const u8[:]) {
    ie.saved_text = copy_buf(v);
    if ie.phase != EditPhase.Editing {
        ie.revision += 1;
        ie.phase = EditPhase.Idle;
        ie.message.resize(0);
    }
}

fn fail_validation(ie: InlineEdit&, msg: const u8[:]) {
    ie.message = copy_buf(msg);
    if msg.len > 0 && ie.phase == EditPhase.Saving {
        ie.phase = EditPhase.Editing;
    }
}

fn clear_validation(ie: InlineEdit&) {
    ie.message.resize(0);
}

fn finish_ok(ie: InlineEdit&, rev: u64) {
    if ie.phase != EditPhase.Saving || rev != ie.revision {
        return;
    }
    ie.saved_text = ie.draft_text;
    ie.phase = EditPhase.Saved;
    ie.message.resize(0);
    ie.clock.restart(kui::disabled_motion());
}

fn finish_err(ie: InlineEdit&, rev: u64, msg: const u8[:]) {
    if ie.phase != EditPhase.Saving || rev != ie.revision {
        return;
    }
    ie.message = copy_buf(msg);
    ie.phase = EditPhase.Failed;
    ie.clock.restart(kui::disabled_motion());
}

fn no_validator(trimmed: const u8[:]) -> const u8[:] {
    let _ = trimmed;
    ""
}

fn check_problem<V>(ie: const InlineEdit&, ui: const kui_ui::Ui&, raw: const u8[:]) -> const u8[:] {
    let trimmed = trim_edges(raw);
    let custom = V(trimmed);
    if custom.len > 0 { return custom; }
    if ie.require_non_empty && trimmed.len == 0 {
        if ie.empty_error.len > 0 { return ie.empty_error; }
        return kui::tr(ui, "Enter a value.", "请输入内容。");
    }
    ""
}

fn begin_editing(ie: InlineEdit&, ui: kui_ui::Ui&) {
    if ie.phase == EditPhase.Saving { return; }
    let seed = if ie.phase == EditPhase.Failed { copy_buf(ie.draft_text) } else { copy_buf(ie.saved_text) };
    ie.phase = EditPhase.Editing;
    ie.message.resize(0);
    ie.editor.mode = if ie.multi { kui::InputMode.InlineMulti } else { kui::InputMode.InlineSingle };
    ie.editor.placeholder = ie.label;
    ie.editor.set_text(seed);
    ie.editor.select_all = true;
    ie.editor.was_focused = true;
    ie.group_focused = true;
    ui.set_focus(ie.editor.id, false);
}

fn cancel_editing(ie: InlineEdit&, ui: kui_ui::Ui&, edit_id: u64, keyboard: bool) {
    ie.phase = EditPhase.Idle;
    ie.message.resize(0);
    ie.group_focused = false;
    ie.editor.was_focused = false;
    ui.set_focus(edit_id, keyboard);
}

fn start_save(ie: InlineEdit&, ui: kui_ui::Ui&, rm: bool) -> SaveRequest {
    ie.phase = EditPhase.Saving;
    ie.message.resize(0);
    ie.revision += 1;
    ie.clock.restart(rm);
    ie.group_focused = false;
    ie.editor.was_focused = false;
    ui.request_animation_frame();
    SaveRequest {
        revision: ie.revision,
        submitted: true,
        value: to_bytes(ie.draft_text),
    }
}

fn submit_editing<V>(
    ie: InlineEdit&,
    ui: kui_ui::Ui&,
    edit_id: u64,
    restore: bool,
    restore_keyboard: bool,
    rm: bool,
) -> SaveRequest {
    let problem = check_problem(ie, ui, ie.editor.text_value(), V);
    if problem.len > 0 {
        ie.message = copy_buf(problem);
        return SaveRequest { revision: ie.revision, submitted: false, value: [] };
    }
    let raw = ie.editor.text_value();
    ie.draft_text = if ie.multi {
        copy_buf(trim_edges(raw))
    } else {
        collapse_whitespace(raw)
    };
    var req = SaveRequest { revision: ie.revision, submitted: false, value: [] };
    if ie.draft_text == ie.saved_text {
        ie.phase = EditPhase.Idle;
        ie.message.resize(0);
        ie.group_focused = false;
        ie.editor.was_focused = false;
    } else {
        req = start_save(ie, ui, rm);
    }
    if restore {
        ui.set_focus(edit_id, restore_keyboard);
    }
    req
}

fn render_impl<V>(ie: InlineEdit&, ui: kui_ui::Ui&) -> i32, SaveRequest {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(ie.id_str);
    let edit_id = kui_ui::eid_child(base, "edit");
    let area_id = kui_ui::eid_child(base, "edit-area");
    let shell_id = kui_ui::eid_child(base, "shell");
    let save_id = kui_ui::eid_child(base, "save");
    let cancel_id = kui_ui::eid_child(base, "cancel");
    let retry_id = kui_ui::eid_child(base, "retry");
    let msg_id = kui_ui::eid_child(base, "message");

    // Ensure editor identity and mode always match the component configuration.
    let expected_ed_id = kui_ui::eid_child(base, "editor");
    if ie.editor.id == 0 { ie.editor.id = expected_ed_id; }
    ie.editor.mode = if ie.multi { kui::InputMode.InlineMulti } else { kui::InputMode.InlineSingle };

    var req = SaveRequest { revision: ie.revision, submitted: false, value: [] };
    var just_began = false;

    // 1. Resting trigger activation (click or keyboard Enter/Return/Space)
    if ie.phase != EditPhase.Editing && ie.phase != EditPhase.Saving && ui.was_clicked(edit_id) {
        begin_editing(ie, ui);
        just_began = true;
    }

    // 2. Retry button activation in Failed phase
    if ie.phase == EditPhase.Failed && ui.was_clicked(retry_id) {
        req = start_save(ie, ui, rm);
    }

    // 3. Active editing input handling (skipped on the same frame editing began)
    if ie.phase == EditPhase.Editing && !just_began {
        let cancel_clicked = ui.was_clicked(cancel_id);
        let save_clicked = ui.was_clicked(save_id);
        let cancel_kbd = ui.was_clicked_keyboard(cancel_id);
        let save_kbd = ui.was_clicked_keyboard(save_id);

        // Pointer click inside the editor shell focuses the editor and places the caret.
        if !cancel_clicked && !save_clicked {
            let shell_b = ui.bounds_of(shell_id);
            let ed_b = ui.bounds_of(ie.editor.id);
            var ev_i: i64 = 0;
            while ev_i < ui.events.len {
                let ev = ui.events[ev_i];
                if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 {
                    let pt = kui_ui::point(ev.x, ev.y);
                    if shell_b.contains(pt) || ed_b.contains(pt) {
                        ui.set_focus(ie.editor.id, false);
                        if ev.clicks >= 2 {
                            ie.editor.select_all = true;
                        } else if !ie.multi && ed_b.size.width > 0.0 {
                            ie.editor.cursor = nearest_caret_offset(ie.editor.text_value(), ev.x - ed_b.origin.x, 23.0);
                            ie.editor.select_all = false;
                        } else {
                            ie.editor.select_all = false;
                        }
                    }
                }
                ev_i += 1;
            }
        }

        let in_group = ui.is_focused(ie.editor.id) || ui.is_focused(save_id) || ui.is_focused(cancel_id);
        let ed_ev = ie.editor.handle_input(ui);
        let area_b = ui.bounds_of(area_id);
        let msg_b = ui.bounds_of(msg_id);
        let has_area = area_b.size.width > 0.0 && area_b.size.height > 0.0;
        let outside_click = if !has_area {
            false
        } else if msg_b.size.width > 0.0 && msg_b.size.height > 0.0 {
            ui.mouse_down_outside2(area_b, msg_b)
        } else {
            ui.mouse_down_outside(area_b)
        };
        let group_blurred = (ie.group_focused && !in_group) || (ed_ev == kui::EditEvent.Blurred && !in_group);
        let escape_hit = ed_ev == kui::EditEvent.Cancelled || (in_group && ui.key_pressed_named("Escape"));

        if cancel_clicked || escape_hit {
            cancel_editing(ie, ui, edit_id, escape_hit || cancel_kbd);
        } else if save_clicked || ed_ev == kui::EditEvent.Submitted {
            let kbd = ed_ev == kui::EditEvent.Submitted || save_kbd;
            req = submit_editing(ie, ui, edit_id, true, kbd, rm, V);
        } else if outside_click || group_blurred {
            ie.group_focused = false;
            ie.editor.was_focused = false;
            req = submit_editing(ie, ui, edit_id, false, false, rm, V);
        } else {
            if ed_ev == kui::EditEvent.Changed && ie.message.len > 0 {
                let next_msg = check_problem(ie, ui, ie.editor.text_value(), V);
                ie.message = copy_buf(next_msg);
            }
            ie.group_focused = in_group;
        }
    }

    var phase_age: f32 = 1.6;
    if ie.phase == EditPhase.Saving {
        let a, act = ie.clock.time(60.0, rm);
        phase_age = a;
        if act { ui.request_animation_frame(); }
    } else if ie.phase == EditPhase.Saved {
        let a, act = ie.clock.time(1.6, rm);
        phase_age = a;
        if act { ui.request_animation_frame(); }
    }

    let is_title = !ie.multi;
    let measured_base = ui.bounds_of(base).size.width;
    let avail_row_w = if measured_base > 0.0 {
        measured_base
    } else {
        max(60.0, min(ui.viewport_w - 32.0, 440.0) - 50.0)
    };

    var root = kui_ui::div(ui)
        .id_u64(base)
        .w_full().min_w_0()
        .flex_col().items_start().gap(3.0)
        .text_color(p.ink);

    if ie.phase == EditPhase.Editing {
        let val = ie.editor.text_value();
        let formula_w = max(60.0, min(ui.viewport_w, 440.0) - 118.0);
        let max_ed_w = if measured_base > 0.0 {
            min(formula_w, max(60.0, measured_base - 64.0))
        } else {
            min(formula_w, max(60.0, avail_row_w - 64.0))
        };
        let border_col = if ie.message.len > 0 { p.danger } else { p.ink };
        let selection_col = p.ink.opacity(0.18);

        var ed_shell = kui_ui::div(ui)
            .id_u64(shell_id)
            .min_w_0()
            .px_pad(7.0)
            .rounded(r)
            .bg(p.panel)
            .border_1().border_color(border_col)
            .cursor_text();

        if is_title {
            let measured_w = kui::label_advance(val, 23.0);
            let single_w = min(max(110.0, measured_w + 20.0), max_ed_w);
            ed_shell = ed_shell
                .w(single_w).h(36.0).flex_none()
                .flex_row().items_center()
                .child(kui::input_line(ui, ie.editor, ie.label, 23.0, 34.0, p.ink, p.faint, selection_col));
        } else {
            let wrap_w = max(40.0, max_ed_w - 16.0);
            let rows = kui_ui::clampf(count_wrapped_rows(val, wrap_w, 14.0), 2.0, 9.0);
            let ed_h = rows * 21.0 + 8.0;
            let inner_h = rows * 21.0;
            ed_shell = ed_shell
                .flex_1().h(ed_h).py_pad(3.0)
                .flex_col()
                .child(kui::input_multi(ui, ie.editor, ie.label, 14.0, 21.0, inner_h, inner_h, p.ink, p.faint, selection_col));
        }

        let save_lbl = kui::tr(ui, "Save", "保存");
        let cancel_lbl = kui::tr(ui, "Cancel", "取消");

        let save_btn = kui::face(ui, "save", save_lbl, 28.0, r, kui::Tone.Primary)
            .id_u64(save_id)
            .mt(4.0).w(28.0)
            .border_1().border_color(p.bright)
            .hover_bg(p.hover)
            .child(kui::glyph_icon(ui, kui::Glyph.Check, 15.0, p.inverse));

        let cancel_btn = kui::face(ui, "cancel", cancel_lbl, 28.0, r, kui::Tone.Surface)
            .id_u64(cancel_id)
            .mt(4.0).w(28.0)
            .border_1().border_color(p.line)
            .hover_bg(p.hover)
            .child(kui::glyph_icon(ui, kui::Glyph.Close, 15.0, p.secondary));

        var edit_row = kui_ui::div(ui)
            .id_u64(area_id)
            .flex_row().items_start().gap(4.0)
            .child(ed_shell)
            .child(save_btn)
            .child(cancel_btn);
        if !is_title {
            edit_row = edit_row.w_full();
        }
        root = root.child(edit_row);
    } else {
        let disp: const u8[:] = if ie.phase == EditPhase.Saving { ie.draft_text } else { ie.saved_text };
        let shown: const u8[:] = if disp.len == 0 { ie.label } else { disp };
        let aria_name = str(ie.label, ": ", disp);
        let hov = ui.is_hovered(edit_id);

        var text_node = kui_ui::text_el(ui, shown)
            .min_w_0()
            .text_size(if is_title { 23.0 } else { 14.0 })
            .text_color(p.ink);
        if is_title {
            text_node = text_node.font_semibold();
        } else {
            text_node = text_node.line_height(21.0);
        }

        var row = kui_ui::div(ui)
            .id_u64(edit_id)
            .role(kgpui::Role.Button)
            .aria_label(aria_name)
            .tab_index(0)
            .max_w(avail_row_w)
            .flex_row().items_center().gap(5.0)
            .rounded(r).px_pad(2.0)
            .hover_bg(p.hover)
            .cursor_pointer().focus_ring(p.ink)
            .child(text_node);

        if ie.phase == EditPhase.Saving {
            row = row.child(kui::glyph_spinner(ui, 14.0, (phase_age * 5.0) % 1.0, p.secondary));
        } else if ie.phase == EditPhase.Saved && phase_age < 1.6 {
            let check_a = min(1.0, phase_age / 0.2);
            row = row.child(
                kui_ui::div(ui).flex_none().opacity(check_a)
                    .child(kui::glyph_icon(ui, kui::Glyph.Check, 15.0, p.success))
            );
        } else {
            row = row.child(
                kui_ui::div(ui).flex_none().opacity(if hov { 1.0 } else { 0.0 })
                    .child(kui::glyph_icon(ui, kui::Glyph.Edit, 13.0, p.faint))
            );
        }
        root = root.child(row);
    }

    if ie.message.len > 0 {
        var msg_row = kui_ui::div(ui)
            .id_u64(msg_id)
            .role(kgpui::Role.Alert)
            .flex_row().items_center().gap(6.0)
            .child(kui_ui::text_el(ui, ie.message).text_size(13.0).text_color(p.danger));
        if ie.phase == EditPhase.Failed {
            let retry_lbl = kui::tr(ui, "Retry", "重试");
            msg_row = msg_row.child(
                kui::face(ui, "retry", retry_lbl, 24.0, r, kui::Tone.Clear)
                    .id_u64(retry_id)
                    .hover_bg(p.hover)
                    .child(kui_ui::text_el(ui, retry_lbl))
            );
        }
        root = root.child(msg_row);
    }

    return root.idx, req;
}

fn render_with<V>(ie: InlineEdit&, ui: kui_ui::Ui&) -> kui_ui::El, SaveRequest {
    let idx, req = render_impl(ie, ui, V);
    return kui_ui::El { idx: idx, ui: ui }, req;
}

fn render(ie: InlineEdit&, ui: kui_ui::Ui&) -> kui_ui::El, SaveRequest {
    let idx, req = render_impl(ie, ui, no_validator);
    return kui_ui::El { idx: idx, ui: ui }, req;
}

// --- Story host (`apps/story/src/family_story/fields.rs` `Demo::Project`) ---

struct PendingSave {
    active: bool = false,
    revision: u64 = 0,
    fail: bool = false,
    started_at: f64 = 0.0,
}

struct DemoState {
    name: InlineEdit = InlineEdit {},
    desc: InlineEdit = InlineEdit {},
    name_save: PendingSave = PendingSave {},
    desc_save: PendingSave = PendingSave {},
    fail_next: bool = false,
    edited: bool = false,
    sw: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
}

var demo_slots: DemoState[>..] = [];

fn demo_slot_index(ui: const kui_ui::Ui&) -> i64 {
    if ui.preview_slot >= 0 && ui.preview_slot < 24 { return ui.preview_slot; }
    0
}

fn demo_state_mut(ui: const kui_ui::Ui&) -> DemoState& {
    let idx = demo_slot_index(ui);
    if demo_slots.len <= idx {
        demo_slots.resize(idx + 1, DemoState {});
    }
    return demo_slots[idx];
}

fn init_demo_state(st: DemoState&, ui: const kui_ui::Ui&) {
    let def_name = kui::tr(ui, "Atlas web app", "Atlas 网页应用");
    let def_desc = kui::tr(
        ui,
        "Offline-first field notes for the Atlas survey team. Drafts sync the moment a connection returns.",
        "为 Atlas 调研团队提供离线优先的现场笔记。网络恢复后，草稿会立即同步。",
    );
    st.name = new("name", kui::tr(ui, "Project name", "项目名称"), def_name)
        .require_non_empty(kui::tr(ui, "Give the project a name.", "请填写项目名称。"));
    st.desc = new("description", kui::tr(ui, "Description", "描述"), def_desc)
        .multiline();
    st.name_save = PendingSave {};
    st.desc_save = PendingSave {};
    st.fail_next = false;
    st.edited = false;
    st.sw = kui_ui::slide_snappy(0.0);
}

fn tick_demo_save(ie: InlineEdit&, ps: PendingSave&, edited: bool&, ui: kui_ui::Ui&, now: f64) {
    if !ps.active { return; }
    if now - ps.started_at >= 0.45 {
        let rev = ps.revision;
        let fail = ps.fail;
        ps.active = false;
        if fail {
            ie.finish_err(rev, kui::tr(ui, "Couldn’t save changes.", "未能保存更改。"));
        } else {
            ie.finish_ok(rev);
            edited = true;
        }
    } else {
        ui.request_animation_frame();
    }
}

fn schedule_demo_save(
    req: const SaveRequest&,
    ps: PendingSave&,
    fail_next: bool&,
    sw: kui_ui::Slide&,
    ui: kui_ui::Ui&,
    now: f64,
    rm: bool,
) {
    if !req.submitted { return; }
    let do_fail = fail_next;
    fail_next = false;
    sw.set(0.0, rm);
    ps.active = true;
    ps.revision = req.revision;
    ps.fail = do_fail;
    ps.started_at = now;
    ui.request_animation_frame();
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = is_zh(ui);
    let now = kui_ui::now_secs();
    let sid = kui_ui::eid_hash("demo:inline-edit");
    let fail_id = kui_ui::eid_hash("fail");

    let st .= demo_state_mut(ui);
    var need_init = false;
    {
        let session .= ui.state_of(sid);
        if !session.initialized || session.bool_val != zh {
            session.initialized = true;
            session.bool_val = zh;
            need_init = true;
        }
    }
    if need_init {
        init_demo_state(st, ui);
    }

    // Resolve simulated 450ms async host saves (never skipped under reduced_motion).
    tick_demo_save(st.name, st.name_save, st.edited, ui, now);
    tick_demo_save(st.desc, st.desc_save, st.edited, ui, now);

    if ui.was_clicked(fail_id) {
        st.fail_next = !st.fail_next;
        st.sw.set(if st.fail_next { 1.0 } else { 0.0 }, rm);
    }

    let name_el, name_req = st.name.render(ui);
    let desc_el, desc_req = st.desc.render(ui);

    schedule_demo_save(name_req, st.name_save, st.fail_next, st.sw, ui, now, rm);
    schedule_demo_save(desc_req, st.desc_save, st.fail_next, st.sw, ui, now, rm);

    let sw_raw, sw_act = st.sw.value(rm);
    if sw_act { ui.request_animation_frame(); }
    let progress = kui_ui::clamp01(sw_raw);

    let fail_lbl = kui::tr(ui, "Fail the next save", "下次保存失败");
    let switch_track = kui_ui::div(ui)
        .relative()
        .w(42.0).h(24.0).flex_none()
        .rounded_full()
        .bg(p.hover.blend(p.bright.opacity(progress)))
        .child(
            kui_ui::div(ui)
                .absolute().left(3.0 + 18.0 * progress).top(3.0)
                .size(18.0).rounded_full().shadow_sm()
                .bg(kgpui::white().blend(p.inverse.opacity(progress)))
        );

    let switch_row = kui::face(ui, "fail", fail_lbl, 44.0, r, kui::Tone.Clear)
        .id_u64(fail_id)
        .mt(8.0)
        .justify_start()
        .role(kgpui::Role.Switch)
        .aria_toggled(if st.fail_next { kgpui::Toggled.True } else { kgpui::Toggled.False })
        .child(switch_track)
        .child(kui_ui::text_el(ui, fail_lbl).whitespace_nowrap());

    let notice_txt = if st.edited {
        kui::tr(ui, "Last edited by you just now", "你刚刚编辑过")
    } else {
        kui::tr(ui, "Last edited by Emma Collins on Mon 15 Sep", "上次编辑：Emma Collins，9 月 15 日星期一")
    };

    let w_cap = min(440.0, max(1.0, ui.viewport_w - 32.0));
    kui_ui::div(ui)
        .id("inline-edit-card")
        .w(w_cap).max_w(440.0)
        .bg(p.panel).rounded(r).border_1().border_color(p.line)
        .p(24.0).pb(32.0)
        .flex_col().gap(18.0)
        .child(
            kui_ui::div(ui).w_full().min_w_0().flex_col()
                .child(kui_ui::text_el(ui, kui::tr(ui, "Project name", "项目名称")).text_size(13.0).text_color(p.secondary))
                .child(name_el)
        )
        .child(
            kui_ui::div(ui).w_full().min_w_0().flex_col()
                .child(kui_ui::text_el(ui, kui::tr(ui, "Description", "描述")).text_size(13.0).text_color(p.secondary))
                .child(desc_el)
        )
        .child(
            kui_ui::div(ui).w_full().min_w_0().border_t_1().border_color(p.line).pt(12.0).flex_col().items_start()
                .child(switch_row)
        )
        .child(
            kui_ui::text_el(ui, notice_txt)
                .id("inline-edit-notice")
                .mt(-10.0).text_size(12.0).text_color(p.secondary)
        )
}
