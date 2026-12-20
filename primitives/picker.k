// Shared filterable picker primitive for Select and Combobox.
// Exact 1:1 port of KUI registry/src/primitives/picker.rs.

namespace kui;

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
import foundation.tokens;
import foundation.theme;
import .control;
import .family;
import .glyph;
import .editor;
import .flyout;

struct PickerOption {
    value: const u8[:],
    label: const u8[:],
    meta: const u8[:] = "",
    keywords: const u8[:] = "",
    disabled: bool = false,
}

fn picker_option(value: const u8[:], label: const u8[:]) -> PickerOption {
    PickerOption { value: value, label: label }
}

fn with_keywords(opt: PickerOption, keywords: const u8[:]) -> PickerOption {
    PickerOption { keywords: keywords, ..opt }
}

fn with_meta(opt: PickerOption, meta: const u8[:]) -> PickerOption {
    PickerOption { meta: meta, ..opt }
}

fn with_disabled(opt: PickerOption, disabled: bool = true) -> PickerOption {
    PickerOption { disabled: disabled, ..opt }
}

fn picker_lower_ascii(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn picker_trim(s: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    var hi: i64 = s.len;
    while lo < hi && (s[lo] == ' ' || s[lo] == '\t' || s[lo] == '\n' || s[lo] == '\r') {
        lo += 1;
    }
    while hi > lo && (s[hi - 1] == ' ' || s[hi - 1] == '\t' || s[hi - 1] == '\n' || s[hi - 1] == '\r') {
        hi -= 1;
    }
    s[lo..hi]
}

fn picker_contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    let limit = hay.len - needle.len + 1;
    var i: i64 = 0;
    while i < limit {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if picker_lower_ascii(hay[i + j]) != picker_lower_ascii(needle[j]) {
                ok = false;
                break;
            }
            j += 1;
        }
        if ok { return true; }
        i += 1;
    }
    false
}

fn picker_starts_with_ci(hay: const u8[:], prefix: const u8[:]) -> bool {
    if prefix.len == 0 { return true; }
    if prefix.len > hay.len { return false; }
    var i: i64 = 0;
    while i < prefix.len {
        if picker_lower_ascii(hay[i]) != picker_lower_ascii(prefix[i]) { return false; }
        i += 1;
    }
    true
}

fn picker_option_matches(opt: PickerOption, query: const u8[:]) -> bool {
    let q = picker_trim(query);
    if q.len == 0 { return true; }
    picker_contains_ci(opt.label, q)
        || picker_contains_ci(opt.value, q)
        || picker_contains_ci(opt.keywords, q)
}

fn picker_copy_buf(dst: u8[..256]&, src: const u8[:]) {
    dst.resize(0);
    var n = min(src.len, 256);
    while n > 0 && n < src.len && (src[n] & 0xc0) == 0x80 { n -= 1; }
    if n > 0 { dst.append(src[0..n]); }
}

// Backwards-compatible standalone options list helper.
fn render_picker_options(
    ui: kui_ui::Ui&,
    picker_id: const u8[:],
    options: const PickerOption[:],
    selected_value: const u8[:],
    query: const u8[:],
) -> kui_ui::El, i64 {
    let p = paint_get();
    let r = surface_radius();
    let base = kui_ui::eid_hash(picker_id);
    var picked: i64 = -1;
    var shown: i64 = 0;

    var list = kui_ui::div(ui)
        .role(kgpui::Role.ListBox)
        .flex_col()
        .gap(2.0)
        .p(4.0)
        .w_full()
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line);

    var i: i64 = 0;
    while i < options.len {
        let opt = options[i];
        if !picker_option_matches(opt, query) {
            i += 1;
            continue;
        }
        shown += 1;
        let eid = kui_ui::eid_child(base, opt.value);
        let is_sel = opt.value == selected_value;
        if !opt.disabled && ui.was_clicked(eid) {
            picked = i;
        }
        let row = kui_ui::div(ui)
            .id_u64(eid)
            .role(kgpui::Role.ListBoxOption)
            .aria_label(opt.label)
            .selected(is_sel)
            .tab_index(if opt.disabled { -1 } else { 0 })
            .disabled(opt.disabled)
            .flex_row()
            .items_center()
            .justify_between()
            .h(34.0)
            .px_pad(10.0)
            .rounded(max(4.0, r - 2.0))
            .bg(if is_sel { p.hover } else { kgpui::transparent_black() })
            .when(!opt.disabled && !is_sel) { it.hover_bg(p.hover) }
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(
                kui_ui::div(ui)
                    .flex_row().items_center().gap(8.0)
                    .child(kui_ui::text_el(ui, opt.label).text_size(13.0).font_medium().text_color(if opt.disabled { p.faint } else { p.ink }))
                    .when(opt.meta.len > 0) {
                        it.child(kui_ui::text_el(ui, opt.meta).text_size(12.0).text_color(p.faint))
                    }
            )
            .when(is_sel) { it.child(glyph_icon(ui, Glyph.Check, 14.0, p.bright)) };
        list = list.child(row);
        i += 1;
    }
    if shown == 0 {
        list = list.child(
            kui_ui::div(ui).p(12.0).flex_row().justify_center()
                .child(kui_ui::text_el(ui, tr(ui, "No matches found", "没有匹配项")).text_size(13.0).text_color(p.faint))
        );
    }
    return list, picked;
}

// --- Full 1:1 Picker Primitive (Select & Combobox) ---

struct PickerEvent {
    changed: bool = false,
    has_value: bool = false,
    value_idx: i64 = -1,
}

struct Picker {
    id_str: const u8[:],
    label: const u8[:],
    searchable: bool = false,
    selected_idx: i64 = -1,
    active_row: i64 = -1,
    open: bool = false,
    disabled: bool = false,
    placeholder: const u8[:] = "",
    description: const u8[:] = "",
    editor: Editor = Editor { id: 0, .. },
    query: u8[..256] = [],
    presence: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    height: kui_ui::Slide = kui_ui::Slide {},
    swap: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    old_caption: u8[..256] = [],
    direction: f32 = 1.0,
    last_above: bool = false,
    scroll_reveal_row: i64 = -1,
}

fn picker_trigger_id(id: const u8[:]) -> u64 {
    kui_ui::eid_hash(id)
}

fn picker_label_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "picker-label")
}

fn picker_editor_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "editor")
}

fn picker_clear_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "clear")
}

fn picker_popup_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "picker-popup")
}

fn picker_list_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "picker-list")
}

fn picker_option_id(id: const u8[:], idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "choice"), idx)
}

fn picker_new(id: const u8[:], label: const u8[:], searchable: bool = false) -> Picker {
    let base = kui_ui::eid_hash(id);
    let ed = Editor {
        id: kui_ui::eid_child(base, "editor"),
        mode: InputMode.Combobox,
        placeholder: "",
        ..
    };
    Picker {
        id_str: id,
        label: label,
        searchable: searchable,
        selected_idx: -1,
        active_row: -1,
        open: false,
        disabled: false,
        placeholder: "",
        description: "",
        editor: ed,
        query: [],
        presence: kui_ui::slide_snappy(0.0),
        height: kui_ui::slide_new(0.0),
        swap: kui_ui::phase_clock_new(),
        old_caption: [],
        direction: 1.0,
        last_above: false,
        scroll_reveal_row: -1,
    }
}

fn with_placeholder(pk: Picker, s: const u8[:]) -> Picker {
    var out = pk;
    out.placeholder = s;
    out.editor.placeholder = s;
    out
}

fn with_description(pk: Picker, s: const u8[:]) -> Picker {
    Picker { description: s, ..pk }
}

fn with_disabled(pk: Picker, disabled: bool) -> Picker {
    var out = pk;
    out.disabled = disabled;
    out.editor.disabled = disabled;
    out
}

fn picker_find_key(options: const PickerOption[:], key: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < options.len {
        if options[i].value == key { return i; }
        i += 1;
    }
    -1
}

fn with_value(pk: Picker, options: const PickerOption[:], key: const u8[:]) -> Picker {
    var out = pk;
    out.selected_idx = picker_find_key(options, key);
    out
}

fn is_open(pk: const Picker&) -> bool {
    pk.open
}

fn value(pk: const Picker&, options: const PickerOption[:]) -> const u8[:], bool {
    if pk.selected_idx >= 0 && pk.selected_idx < options.len {
        return options[pk.selected_idx].value, true;
    }
    return "", false;
}

fn picker_placeholder_text(pk: const Picker&, ui: const kui_ui::Ui&) -> const u8[:] {
    if pk.placeholder.len > 0 { return pk.placeholder; }
    if pk.searchable {
        return tr(ui, "Search or select…", "搜索或选择…");
    }
    tr(ui, "Select an option", "选择一项")
}

fn picker_caption_text(pk: const Picker&, ui: const kui_ui::Ui&, options: const PickerOption[:]) -> const u8[:] {
    if pk.selected_idx >= 0 && pk.selected_idx < options.len {
        return options[pk.selected_idx].label;
    }
    picker_placeholder_text(pk, ui)
}

// Reflect a host selection without echoing an input event. `has_key = false` clears the field.
fn set_value(
    pk: Picker&,
    options: const PickerOption[:],
    key: const u8[:],
    has_key: bool = true,
    rm: bool = false,
) {
    var next_idx: i64 = -1;
    if has_key {
        let found = picker_find_key(options, key);
        if found < 0 { return; }
        next_idx = found;
    }
    if next_idx != pk.selected_idx {
        if pk.selected_idx >= 0 && pk.selected_idx < options.len {
            picker_copy_buf(pk.old_caption, options[pk.selected_idx].label);
        } else if pk.placeholder.len > 0 {
            picker_copy_buf(pk.old_caption, pk.placeholder);
        } else {
            picker_copy_buf(pk.old_caption, if pk.searchable { "Search or select…" } else { "Select an option" });
        }
        pk.direction = if next_idx >= 0 && pk.selected_idx >= 0 && next_idx < pk.selected_idx {
            -1.0
        } else if next_idx < 0 && pk.selected_idx >= 0 {
            -1.0
        } else {
            1.0
        };
        pk.selected_idx = next_idx;
        pk.swap.restart(rm);
    }
}

fn picker_collect_visible(options: const PickerOption[:], query: const u8[:], visible: i64[>..]&) {
    visible.resize(0);
    var i: i64 = 0;
    while i < options.len {
        if picker_option_matches(options[i], query) {
            visible.push(i);
        }
        i += 1;
    }
}

fn picker_first_enabled(options: const PickerOption[:], visible: const i64[:]) -> i64 {
    var vi: i64 = 0;
    while vi < visible.len {
        let idx = visible[vi];
        if idx >= 0 && idx < options.len && !options[idx].disabled { return idx; }
        vi += 1;
    }
    -1
}

fn picker_last_enabled(options: const PickerOption[:], visible: const i64[:]) -> i64 {
    var vi: i64 = visible.len - 1;
    while vi >= 0 {
        let idx = visible[vi];
        if idx >= 0 && idx < options.len && !options[idx].disabled { return idx; }
        vi -= 1;
    }
    -1
}

fn picker_highlight(pk: Picker&, visible: const i64[:], opt_idx: i64) {
    pk.active_row = opt_idx;
    var vi: i64 = 0;
    while vi < visible.len {
        if visible[vi] == opt_idx {
            pk.scroll_reveal_row = vi;
            return;
        }
        vi += 1;
    }
}

fn picker_step(pk: Picker&, options: const PickerOption[:], visible: const i64[:], down: bool) {
    var enabled: i64[>..] = [];
    var vi: i64 = 0;
    while vi < visible.len {
        let idx = visible[vi];
        if idx >= 0 && idx < options.len && !options[idx].disabled {
            enabled.push(idx);
        }
        vi += 1;
    }
    if enabled.len == 0 { return; }
    let n = enabled.len;
    var pos: i64 = -1;
    var ei: i64 = 0;
    while ei < n {
        if enabled[ei] == pk.active_row {
            pos = ei;
            break;
        }
        ei += 1;
    }
    let next_pos = if down {
        if pos < 0 { 0 } else { (pos + 1) % n }
    } else {
        if pos < 0 { n - 1 } else { (pos + n - 1) % n }
    };
    picker_highlight(pk, visible, enabled[next_pos]);
}

fn picker_show(
    pk: Picker&,
    ui: kui_ui::Ui&,
    options: const PickerOption[:],
    visible: i64[>..]&,
    list_id: u64,
    trig_id: u64,
    rm: bool,
    keyboard: bool,
    clear_query: bool = true,
) {
    if pk.open || pk.disabled { return; }
    pk.open = true;
    if clear_query {
        pk.query.resize(0);
        if pk.searchable {
            pk.editor.set_text("");
        }
    }
    picker_collect_visible(options, pk.query, visible);
    ui.state_of(list_id).scroll_y = 0.0;
    pk.scroll_reveal_row = -1;
    if pk.searchable {
        pk.active_row = -1;
        ui.set_focus(pk.editor.id, keyboard);
        pk.editor.was_focused = true;
    } else {
        if pk.selected_idx >= 0 && pk.selected_idx < options.len && !options[pk.selected_idx].disabled {
            pk.active_row = pk.selected_idx;
        } else {
            pk.active_row = picker_first_enabled(options, visible);
        }
        ui.set_focus(trig_id, keyboard);
    }
    pk.presence.duration(1.0, 0.24, rm);
    pk.height.reset(max(1, visible.len) * 36.0);
    ui.request_animation_frame();
}

fn picker_close(pk: Picker&, ui: kui_ui::Ui&, rm: bool) {
    if !pk.open { return; }
    pk.open = false;
    pk.presence.duration(0.0, 0.12, rm);
    pk.query.resize(0);
    if pk.searchable {
        pk.editor.set_text("");
    }
    ui.request_animation_frame();
}

fn picker_choose(
    pk: Picker&,
    ui: kui_ui::Ui&,
    options: const PickerOption[:],
    opt_idx: i64,
    rm: bool,
    ev_out: PickerEvent&,
) {
    if pk.disabled || opt_idx < 0 || opt_idx >= options.len || options[opt_idx].disabled {
        return;
    }
    let prev = pk.selected_idx;
    let cur_caption = picker_caption_text(pk, ui, options);
    picker_copy_buf(pk.old_caption, cur_caption);
    pk.direction = if prev >= 0 && prev > opt_idx { -1.0 } else { 1.0 };
    pk.selected_idx = opt_idx;
    picker_close(pk, ui, rm);
    if prev != opt_idx {
        pk.swap.restart(rm);
        ev_out = PickerEvent { changed: true, has_value: true, value_idx: opt_idx };
    }
    ui.request_animation_frame();
}

// Type-ahead character extraction for non-searchable Select (matches Rust picker.rs:341-357).
fn picker_extract_typeahead(ui: const kui_ui::Ui&, out: u8[..256]&) -> bool {
    out.resize(0);
    var ei: i64 = 0;
    while ei < ui.events.len {
        let item = ui.events[ei];
        if item.ctrl || item.meta || item.alt {
            ei += 1;
            continue;
        }
        if item.kind == kui_ui::UiEventKind.KeyDown {
            let k = ui.event_key_name(item);
            if k.len > 0 && k != " " {
                let cp, nxt = kui_ui::utf8_next(k, 0);
                if nxt == k.len && cp > 32 {
                    out.append(k);
                    return true;
                }
            }
        } else if item.kind == kui_ui::UiEventKind.TextInput {
            if item.codepoint > 32 {
                append_utf8(out, item.codepoint);
                return out.len > 0;
            }
            let raw = ui.event_key_name(item);
            if raw.len > 0 && raw != " " {
                let cp, nxt = kui_ui::utf8_next(raw, 0);
                if nxt == raw.len && cp > 32 {
                    out.append(raw);
                    return true;
                }
            }
        }
        ei += 1;
    }
    false
}

fn picker_render(
    pk: Picker&,
    ui: kui_ui::Ui&,
    options: const PickerOption[:],
) -> kui_ui::El, PickerEvent {
    let p = paint_get();
    let radius = theme_global().tokens.radius.md;
    let rm = disabled_motion() || ui.reduced_motion;

    let base = kui_ui::eid_hash(pk.id_str);
    let trig_id = base;
    let label_id = kui_ui::eid_child(base, "picker-label");
    let clear_id = kui_ui::eid_child(base, "clear");
    let popup_id = kui_ui::eid_child(base, "picker-popup");
    let list_id = kui_ui::eid_child(base, "picker-list");
    let origin_id = kui_ui::eid_child(base, "origin");
    let closing_id = kui_ui::eid_child(base, "closing");

    if pk.editor.id == 0 {
        pk.editor.id = kui_ui::eid_child(base, "editor");
        pk.editor.mode = InputMode.Combobox;
    }
    pk.editor.disabled = pk.disabled;
    if pk.selected_idx >= options.len {
        pk.selected_idx = -1;
    }

    var ev = PickerEvent {
        changed: false,
        has_value: pk.selected_idx >= 0 && pk.selected_idx < options.len,
        value_idx: pk.selected_idx,
    };

    let trig_b = ui.bounds_of(trig_id);
    let popup_b = ui.bounds_of(popup_id);
    let label_b = ui.bounds_of(label_id);
    let was_open = pk.open;

    var visible: i64[>..] = [];
    picker_collect_visible(options, if pk.searchable { pk.query } else { "" }, visible);

    // Detect pointer click on an option row while open (must run before blur/outside checks).
    var opt_clicked: i64 = -1;
    if was_open && !pk.disabled {
        var vi: i64 = 0;
        while vi < visible.len {
            let opt_i = visible[vi];
            if opt_i >= 0 && opt_i < options.len && !options[opt_i].disabled {
                let oid = picker_option_id(pk.id_str, opt_i);
                if ui.was_clicked(oid) {
                    opt_clicked = opt_i;
                    break;
                }
            }
            vi += 1;
        }
    }

    let has_bounds = (trig_b.size.width > 0.0 || trig_b.size.height > 0.0)
        || (popup_b.size.width > 0.0 || popup_b.size.height > 0.0);
    let outside_down = has_bounds
        && ui.mouse_down_outside2(trig_b, popup_b)
        && !ui.mouse_down_in(label_b);

    if pk.searchable {
        let had_val_or_query = pk.selected_idx >= 0 || pk.editor.value.len > 0;
        let clear_clicked = !pk.disabled && had_val_or_query && ui.was_clicked(clear_id);
        let ed_was_focused = pk.editor.was_focused;
        let ed_focused_now = ui.is_focused(pk.editor.id);
        let ed_ev = pk.editor.handle_input(ui);

        if pk.disabled {
            if pk.open { picker_close(pk, ui, rm); }
        } else if clear_clicked {
            let had_sel = pk.selected_idx >= 0;
            pk.selected_idx = -1;
            pk.editor.set_text("");
            pk.query.resize(0);
            if !pk.open {
                picker_show(pk, ui, options, visible, list_id, trig_id, rm, ui.click_from_keyboard, true);
            } else {
                picker_collect_visible(options, pk.query, visible);
                pk.active_row = -1;
                ui.state_of(list_id).scroll_y = 0.0;
                ui.set_focus(pk.editor.id, ui.click_from_keyboard);
                pk.editor.was_focused = true;
            }
            if had_sel {
                ev = PickerEvent { changed: true, has_value: false, value_idx: -1 };
            }
        } else if opt_clicked >= 0 {
            picker_choose(pk, ui, options, opt_clicked, rm, ev);
            ui.set_focus(pk.editor.id, false);
            pk.editor.was_focused = true;
        } else if ui.was_clicked(label_id) || ui.was_clicked_pointer(trig_id) || ui.was_clicked_pointer(pk.editor.id) {
            if !pk.open {
                picker_show(pk, ui, options, visible, list_id, trig_id, rm, ui.click_from_keyboard, true);
            } else {
                ui.set_focus(pk.editor.id, ui.click_from_keyboard);
                pk.editor.was_focused = true;
            }
        } else if was_open && outside_down {
            picker_close(pk, ui, rm);
        } else if was_open && ui.key_pressed_named("Tab") {
            picker_close(pk, ui, rm);
        } else if ed_ev == EditEvent.Cancelled {
            picker_close(pk, ui, rm);
            ui.set_focus(pk.editor.id, true);
            pk.editor.was_focused = true;
        } else if ed_ev == EditEvent.Blurred {
            if was_open {
                if ui.mouse_down_in(popup_b) {
                    ui.set_focus(pk.editor.id, false);
                    pk.editor.was_focused = true;
                } else {
                    picker_close(pk, ui, rm);
                }
            }
        } else if ed_ev == EditEvent.Changed {
            if !pk.open && pk.editor.value.len > 0 && ed_focused_now {
                picker_copy_buf(pk.query, picker_trim(pk.editor.text_value()));
                picker_show(pk, ui, options, visible, list_id, trig_id, rm, true, false);
            } else if pk.open {
                picker_copy_buf(pk.query, picker_trim(pk.editor.text_value()));
                picker_collect_visible(options, pk.query, visible);
                pk.active_row = -1;
                ui.state_of(list_id).scroll_y = 0.0;
                ui.request_animation_frame();
            }
        } else if ed_ev == EditEvent.NavigateDown {
            if pk.open {
                picker_step(pk, options, visible, true);
            } else {
                picker_show(pk, ui, options, visible, list_id, trig_id, rm, true, true);
            }
        } else if ed_ev == EditEvent.NavigateUp {
            if pk.open {
                picker_step(pk, options, visible, false);
            } else {
                picker_show(pk, ui, options, visible, list_id, trig_id, rm, true, true);
            }
        } else if ed_ev == EditEvent.Submitted {
            if was_open && pk.active_row >= 0 && pk.active_row < options.len && !options[pk.active_row].disabled {
                picker_choose(pk, ui, options, pk.active_row, rm, ev);
                ui.set_focus(pk.editor.id, true);
                pk.editor.was_focused = true;
            }
        } else if pk.open && ed_focused_now && ui.key_pressed_named("Home") {
            let first = picker_first_enabled(options, visible);
            if first >= 0 { picker_highlight(pk, visible, first); }
        } else if pk.open && ed_focused_now && ui.key_pressed_named("End") {
            let last = picker_last_enabled(options, visible);
            if last >= 0 { picker_highlight(pk, visible, last); }
        } else if !was_open && !ed_was_focused && ed_focused_now {
            picker_show(pk, ui, options, visible, list_id, trig_id, rm, ui.focus_visible, true);
        }
    } else {
        // Non-searchable Select
        let trig_focused = ui.is_focused(trig_id);
        if pk.disabled {
            if pk.open { picker_close(pk, ui, rm); }
        } else if opt_clicked >= 0 {
            picker_choose(pk, ui, options, opt_clicked, rm, ev);
            ui.set_focus(trig_id, ui.click_from_keyboard);
        } else if was_open && outside_down && !ui.was_clicked(label_id) {
            picker_close(pk, ui, rm);
        } else if ui.was_clicked(label_id) {
            picker_show(pk, ui, options, visible, list_id, trig_id, rm, false, true);
        } else if ui.was_clicked(trig_id) {
            if was_open {
                if ui.was_clicked_keyboard(trig_id) && pk.active_row >= 0 && pk.active_row < options.len && !options[pk.active_row].disabled {
                    picker_choose(pk, ui, options, pk.active_row, rm, ev);
                    ui.set_focus(trig_id, true);
                } else {
                    picker_close(pk, ui, rm);
                    ui.set_focus(trig_id, ui.click_from_keyboard);
                }
            } else {
                picker_show(pk, ui, options, visible, list_id, trig_id, rm, ui.click_from_keyboard, true);
            }
        } else if was_open && ui.key_pressed_named("Escape") {
            picker_close(pk, ui, rm);
            ui.set_focus(trig_id, true);
        } else if was_open && ui.key_pressed_named("Tab") {
            picker_close(pk, ui, rm);
        } else if was_open || trig_focused {
            if ui.key_pressed_named("Down") {
                if !pk.open {
                    picker_show(pk, ui, options, visible, list_id, trig_id, rm, true, true);
                } else {
                    picker_step(pk, options, visible, true);
                }
            } else if ui.key_pressed_named("Up") {
                if !pk.open {
                    picker_show(pk, ui, options, visible, list_id, trig_id, rm, true, true);
                } else {
                    picker_step(pk, options, visible, false);
                }
            } else if pk.open && ui.key_pressed_named("Home") {
                let first = picker_first_enabled(options, visible);
                if first >= 0 { picker_highlight(pk, visible, first); }
            } else if pk.open && ui.key_pressed_named("End") {
                let last = picker_last_enabled(options, visible);
                if last >= 0 { picker_highlight(pk, visible, last); }
            } else {
                var ta: u8[..256] = [];
                if picker_extract_typeahead(ui, ta) && options.len > 0 {
                    let n = options.len;
                    let base_i = if pk.active_row >= 0 { pk.active_row } else { pk.selected_idx };
                    let start = if base_i >= 0 { base_i + 1 } else { 0 };
                    var j: i64 = 0;
                    while j < n {
                        let cand = (start + j) % n;
                        if !options[cand].disabled && picker_starts_with_ci(options[cand].label, ta) {
                            if pk.open {
                                picker_highlight(pk, visible, cand);
                            } else {
                                picker_choose(pk, ui, options, cand, rm, ev);
                            }
                            break;
                        }
                        j += 1;
                    }
                }
            }
        }
    }

    // Hover moves active row when open and pointer moved.
    if pk.open && !pk.disabled && ui.has_mouse_move() {
        var vi: i64 = 0;
        while vi < visible.len {
            let opt_i = visible[vi];
            if opt_i >= 0 && opt_i < options.len && !options[opt_i].disabled {
                let oid = picker_option_id(pk.id_str, opt_i);
                if ui.is_hovered(oid) && pk.active_row != opt_i {
                    pk.active_row = opt_i;
                }
            }
            vi += 1;
        }
    }

    // Sample open/close presence spring.
    let a_raw, a_active = pk.presence.value(rm);
    if a_active { ui.request_animation_frame(); }
    let a = kui_ui::clamp01(a_raw);

    let has_sel = pk.selected_idx >= 0 && pk.selected_idx < options.len;
    let caption = picker_caption_text(pk, ui, options);
    let field_focused = if pk.searchable {
        ui.is_focused(pk.editor.id)
    } else {
        ui.is_focused(trig_id)
    };
    let field_hovered = !pk.disabled && (ui.is_hovered(trig_id) || (pk.searchable && ui.is_hovered(pk.editor.id)));

    var field = kui_ui::div(ui)
        .id_u64(trig_id)
        .relative()
        .w_full()
        .h(44.0)
        .px_pad(12.0)
        .flex_row()
        .items_center()
        .gap(8.0)
        .bg(p.panel)
        .rounded(radius)
        .border_1()
        .border_color(if (if pk.searchable { ui.is_focus_visible(pk.editor.id) } else { ui.is_focus_visible(trig_id) }) { p.focus } else if field_hovered { p.faint } else { p.line })
        .aria_label(pk.label)
        .expanded(pk.open);
    if pk.disabled {
        field = field.opacity(0.5);
    }

    if pk.searchable {
        let ph_col = if !pk.open && has_sel { p.ink } else { p.secondary };
        var ed_el = input_line(
            ui,
            pk.editor,
            caption,
            14.0,
            42.0,
            p.ink,
            ph_col,
            p.focus.opacity(0.22),
        )
            .aria_label(pk.label)
            .expanded(pk.open)
            .aria_value(caption);
        if pk.description.len > 0 {
            ed_el = ed_el.aria_description(pk.description);
        }
        field = field
            .child(glyph_icon(ui, Glyph.Search, 16.0, p.secondary))
            .child(kui_ui::div(ui).flex_1().min_w_0().h_full().flex_row().items_center().child(ed_el));

        if (has_sel || pk.editor.value.len > 0) && !pk.disabled {
            let clr_lbl = tr(ui, "Clear selection", "清除选择");
            field = field.child(
                kui_ui::div(ui)
                    .id_u64(clear_id)
                    .aria_label(clr_lbl)
                    .role(kgpui::Role.Button)
                    .tab_index(0)
                    .size(22.0)
                    .flex_none()
                    .rounded(radius)
                    .flex_row()
                    .justify_center()
                    .items_center()
                    .cursor_pointer()
                    .hover_bg(p.hover)
                    .focus_ring(p.focus)
                    .child(glyph_icon(ui, Glyph.Close, 13.0, p.secondary))
            );
        }
    } else {
        let swap_age, swap_active = pk.swap.time(0.24, rm);
        if swap_active { ui.request_animation_frame(); }
        let f = kui_ui::ease(swap_age / 0.24);
        let d = pk.direction;

        var val = kui_ui::div(ui)
            .relative()
            .flex_1()
            .min_w_0()
            .overflow_hidden()
            .h(22.0)
            .text_size(14.0)
            .line_height(22.0)
            .font_weight(kui_ui::FontWeight.Regular)
            .text_color(if has_sel { p.ink } else { p.secondary });
        if f < 1.0 && pk.old_caption.len > 0 {
            val = val.child(
                kui_ui::div(ui)
                    .absolute()
                    .top(-4.0 * f * d)
                    .w_full()
                    .opacity(1.0 - f)
                    .child(
                        kui_ui::text_el(ui, pk.old_caption)
                            .text_size(14.0)
                            .line_height(22.0)
                            .font_weight(kui_ui::FontWeight.Regular)
                            .truncate()
                    )
            );
        }
        val = val.child(
            kui_ui::div(ui)
                .relative()
                .top(5.0 * (1.0 - f) * d)
                .w_full()
                .opacity(f)
                .child(
                    kui_ui::text_el(ui, caption)
                        .text_size(14.0)
                        .line_height(22.0)
                        .font_weight(kui_ui::FontWeight.Regular)
                        .truncate()
                )
        );
        field = field
            .role(kgpui::Role.ComboBox)
            .aria_value(caption)
            .tab_index(if pk.disabled { -1 } else { 0 })
            .disabled(pk.disabled)
            .focus_ring(p.focus)
            .child(val);
        if pk.description.len > 0 {
            field = field.aria_description(pk.description);
        }
        if pk.disabled {
            field = field.cursor(kgpui::CursorStyle.Arrow);
        } else {
            field = field.cursor_pointer();
        }
    }

    field = field.child(glyph_chevron_rotated(ui, 16.0, p.secondary, a * PI));

    var root = kui_ui::div(ui)
        .relative()
        .w_full()
        .flex_col()
        .gap(7.0)
        .text_size(14.0)
        .text_color(p.ink)
        .child(
            kui_ui::div(ui)
                .id_u64(label_id)
                .child(kui_ui::text_el(ui, pk.label).text_size(14.0).font_medium().text_color(p.ink))
        )
        .child(field);

    if pk.description.len > 0 {
        root = root.child(
            kui_ui::text_el(ui, pk.description)
                .text_size(12.0)
                .text_color(p.secondary)
        );
    }

    if !pk.open && a < 0.002 {
        return root.child(
            kui_ui::div(ui)
                .id_u64(origin_id)
                .absolute()
                .left(0.0)
                .top(0.0)
                .size(0.0)
        ), ev;
    }

    let vw = ui.viewport_w;
    let vh = ui.viewport_h;
    let limit: f32 = if pk.searchable { min(vh * 0.4, 300.0) } else { 320.0 };
    let room: f32 = if trig_b.size.height > 0.0 {
        max(vh - trig_b.bottom(), trig_b.origin.y) - 26.0
    } else {
        vh - 26.0
    };
    let max_h = max(36.0, min(limit, room));
    let desired = min(max(1, visible.len) * 36.0, max_h);
    pk.height.duration(desired, 0.24, rm);
    let h_raw, h_active = pk.height.value(rm);
    if h_active { ui.request_animation_frame(); }
    let h = max(1.0, min(h_raw, max_h));

    if pk.scroll_reveal_row >= 0 {
        let rst .= ui.state_of(list_id);
        let row_top: f32 = pk.scroll_reveal_row * 36.0;
        let row_bot = row_top + 36.0;
        if row_top < rst.scroll_y {
            rst.scroll_y = row_top;
        } else if row_bot > rst.scroll_y + h {
            rst.scroll_y = row_bot - h;
        }
        pk.scroll_reveal_row = -1;
    }

    var list = kui_ui::div(ui)
        .id_u64(list_id)
        .role(kgpui::Role.ListBox)
        .aria_label(pk.label)
        .w_full()
        .h(h)
        .max_h(max_h)
        .overflow_y_scroll()
        .flex_col();

    if visible.len == 0 {
        list = list.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, "no-matches"))
                .px_pad(12.0)
                .py_pad(8.0)
                .role(kgpui::Role.Status)
                .child(
                    kui_ui::text_el(ui, tr(ui, "No matches found", "没有匹配项"))
                        .text_size(14.0)
                        .text_color(p.secondary)
                )
        );
    }

    var vi: i64 = 0;
    while vi < visible.len {
        let opt_i = visible[vi];
        let item = options[opt_i];
        let oid = picker_option_id(pk.id_str, opt_i);
        let is_sel = pk.selected_idx == opt_i;
        let is_act = pk.active_row == opt_i;

        var row = kui_ui::div(ui)
            .id_u64(oid)
            .role(kgpui::Role.ListBoxOption)
            .aria_label(item.label)
            .selected(is_sel)
            .tab_index(-1)
            .aria_active_descendant(is_act)
            .disabled(item.disabled)
            .w_full()
            .h(36.0)
            .flex_none()
            .px_pad(12.0)
            .rounded(radius)
            .flex_row()
            .items_center()
            .justify_between()
            .gap(8.0)
            .text_size(14.0);
        if is_act {
            row = row.bg(p.hover);
        }
        row = row.child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .child(kui_ui::text_el(ui, item.label).text_size(14.0).text_color(p.ink).truncate())
        );
        if is_sel {
            row = row.child(glyph_icon(ui, Glyph.Check, 15.0, p.ink));
        }
        if item.disabled {
            row = row.opacity(0.45).cursor(kgpui::CursorStyle.Arrow);
        } else if pk.open {
            row = row.cursor_pointer().hover_bg(p.hover);
        }
        list = list.child(row);
        vi += 1;
    }

    let gap_px: f32 = if pk.searchable { 8.0 } else { 6.0 };
    let total_h = h + 12.0;
    let anchor_pt, above = place_anchor_box(trig_b, vw, vh, total_h, gap_px, 10.0);
    pk.last_above = above;
    let sign: f32 = if !above { -1.0 } else { 1.0 };

    var ox: f32 = 0.0;
    var oy: f32 = 0.0;
    let ost = ui.states.get(origin_id);
    if ost != null {
        ox = ost.bounds.origin.x;
        oy = ost.bounds.origin.y;
    } else if trig_b.size.width > 0.0 || trig_b.size.height > 0.0 {
        ox = trig_b.origin.x;
        oy = trig_b.origin.y;
    }

    let panel_w = if trig_b.size.width > 1.0 {
        min(trig_b.size.width, max(1.0, vw - 20.0))
    } else {
        min(320.0, max(1.0, vw - 20.0))
    };
    let px_x = min(max(10.0, anchor_pt.x), max(10.0, vw - 10.0 - panel_w));
    let panel_y = if above {
        let anchor_y = min(vh - 10.0, anchor_pt.y + sign * 6.0 * (1.0 - a));
        max(10.0, anchor_y - total_h)
    } else {
        let raw_y = anchor_pt.y + sign * 6.0 * (1.0 - a);
        min(max(10.0, raw_y), max(10.0, vh - 10.0 - total_h))
    };

    var panel = kui_ui::div(ui)
        .id_u64(popup_id)
        .absolute()
        .overlay()
        .left(px_x - ox)
        .top(panel_y - oy)
        .w(panel_w)
        .p(5.0)
        .rounded(radius)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .text_color(p.ink)
        .shadow_lg()
        .opacity(a)
        .child(list);
    if !pk.open {
        panel = panel.child(kui_ui::div(ui).id_u64(closing_id).absolute().inset_0());
    }
    ui.nodes[panel.idx].style.stop_propagation = true;

    let origin_wrap = kui_ui::div(ui)
        .id_u64(origin_id)
        .absolute()
        .left(0.0)
        .top(0.0)
        .size(0.0)
        .child(panel);
    return root.child(origin_wrap), ev;
}
