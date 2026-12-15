// Shared selection choices primitive powering RadioGroup, SegmentedControl,
// ChipGroup, and MultiSelect. Selection tracks stable option keys.
// Exact 1:1 port of KUI registry/src/primitives/form_choices.rs.

namespace kui;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.style;
import engine.state;
import engine.motion;
import engine.element;
import foundation.tokens;
import foundation.theme;
import .control;
import .family;
import .glyph;
import .editor;
import .form_chrome;

struct FormOption {
    value: const u8[:],
    label: const u8[:],
    description: const u8[:] = "",
    disabled: bool = false,
}

fn form_option(value: const u8[:], label: const u8[:]) -> FormOption {
    FormOption { value: value, label: label }
}

fn with_detail(opt: FormOption, detail: const u8[:]) -> FormOption {
    FormOption { description: detail, ..opt }
}

fn with_disabled(opt: FormOption, disabled: bool = true) -> FormOption {
    FormOption { disabled: disabled, ..opt }
}

enum ChoiceArrangement {
    RadioList,
    Chips,
    Segmented,
    SelectMenu,
    MultiList,
}

fn choices_lower_ascii(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn choices_contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    let limit = hay.len - needle.len + 1;
    var i: i64 = 0;
    while i < limit {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if choices_lower_ascii(hay[i + j]) != choices_lower_ascii(needle[j]) {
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

// Single-select groups have one tab stop. Arrow keys move selection and
// focus together, wrapping past disabled choices in either direction.
fn single_choice(ui: kui_ui::Ui&, base: u64, options: const FormOption[:], selected: i64&) -> f32, bool {
    let before = selected;
    var focused: i64 = -1;
    var i: i64 = 0;
    while i < options.len {
        if options[i].disabled {
            i += 1;
            continue;
        }
        let eid = kui_ui::eid_index(base, i);
        if ui.was_clicked(eid) { selected = i; }
        if ui.is_focused(eid) { focused = i; }
        i += 1;
    }
    if focused >= 0 && options.len > 0 {
        let next = ui.key_pressed_named("Down") || ui.key_pressed_named("Right");
        let prev = ui.key_pressed_named("Up") || ui.key_pressed_named("Left");
        if next || prev {
            let delta: i64 = if next { 1 } else { -1 };
            var step_i: i64 = 0;
            while step_i < options.len {
                focused = (focused + delta + options.len) % options.len;
                if !options[focused].disabled {
                    selected = focused;
                    ui.set_focus(kui_ui::eid_index(base, focused), true);
                    break;
                }
                step_i += 1;
            }
        }
    }
    let rm = disabled_motion() || ui.reduced_motion;
    let st .= ui.state_of(base);
    if selected >= 0 && selected < options.len {
        if !st.initialized || !st.bool_val {
            st.initialized = true;
            st.bool_val = true;
            st.primary_slide.reset(selected);
        } else {
            st.primary_slide.duration(selected, 0.42, rm);
        }
    } else {
        st.initialized = true;
        st.bool_val = false;
        st.primary_slide.reset(0.0);
    }
    let pos, moving = st.primary_slide.value(rm);
    if moving { ui.request_animation_frame(); }
    return pos, before != selected;
}

fn choice_item(ui: kui_ui::Ui&, eid: u64, option: FormOption, on: bool, tab: bool) -> kui_ui::El {
    let p = paint_get();
    var item = kui_ui::div(ui).id_u64(eid).role(kgpui::Role.RadioButton)
        .aria_label(option.label).checked(on).disabled(option.disabled)
        .tab_index(if tab && !option.disabled { 0 } else { -1 })
        .rounded(surface_radius()).focus_ring(p.focus).flex_row().items_center()
        .font_medium().text_size(14.0).line_height(19.6).text_color(if on { p.ink } else { p.secondary });
    if option.disabled { return item.opacity(0.45).cursor(kgpui::CursorStyle.Arrow); }
    item.cursor_pointer()
}

fn choice_tab(options: const FormOption[:], index: i64) -> i64 {
    if index >= 0 && index < options.len && !options[index].disabled { return index; }
    var i: i64 = 0;
    while i < options.len {
        if !options[i].disabled { return i; }
        i += 1;
    }
    -1
}

fn render_radio_group(
    ui: kui_ui::Ui&,
    id_prefix: const u8[:],
    options: const FormOption[:],
    selected_idx: i64&,
    title: const u8[:] = "",
    description: const u8[:] = "",
) -> kui_ui::El, bool {
    let p = paint_get();
    let base = kui_ui::eid_hash(id_prefix);
    let pos, changed = single_choice(ui, base, options, selected_idx);
    let active = choice_tab(options, selected_idx);
    var root = kui_ui::div(ui).id_u64(base).role(kgpui::Role.RadioGroup)
        .aria_label(if title.len > 0 { title } else { id_prefix })
        .w_full().max_w(380.0).flex_col().gap(8.0);
    if title.len > 0 {
        root = root.child(kui_ui::text_el(ui, title).text_size(14.0).line_height(20.0).text_color(p.ink));
    }
    var rows = kui_ui::div(ui).relative().w_full().flex_col().gap(4.0);
    if selected_idx >= 0 && selected_idx < options.len {
        rows = rows.child(kui_ui::div(ui).absolute().left(0.0).right(0.0).top(64.0 * pos)
            .h(60.0).rounded(surface_radius()).bg(p.hover).border_1().border_color(p.faint));
    }
    let rm = disabled_motion() || ui.reduced_motion;
    var i: i64 = 0;
    while i < options.len {
        let opt = options[i];
        let eid = kui_ui::eid_index(base, i);
        let on = i == selected_idx;
        let target: f32 = if on { 1.0 } else { 0.0 };
        let st .= ui.state_of(eid);
        if !st.initialized {
            st.initialized = true;
            st.primary_slide.reset(target);
        }
        st.primary_slide.duration(target, 0.26, rm);
        let v, moving = st.primary_slide.value(rm);
        if moving { ui.request_animation_frame(); }
        let val = kui_ui::clamp01(v);
        let dot = kui_ui::div(ui).size(18.0).flex_none().rounded_full()
            .border_1().border_color(if on { p.bright } else { p.faint })
            .flex_row().items_center().justify_center()
            .child(kui_ui::div(ui).size(10.0 * (0.4 + 0.6 * val)).rounded_full().bg(p.bright.opacity(val)));
        var label = kui_ui::div(ui).flex_1().min_w_0().flex_col().gap(1.0)
            .child(kui_ui::text_el(ui, opt.label));
        if opt.description.len > 0 {
            label = label.child(kui_ui::text_el(ui, opt.description).text_size(12.0).line_height(17.0).text_color(p.faint));
        }
        rows = rows.child(choice_item(ui, eid, opt, on, active == i)
            .w_full().h(60.0).flex_none().px_pad(12.0).gap(10.0)
            .border_1().border_color(p.line.opacity(1.0 - val)).hover_bg(p.hover.opacity(0.4))
            .child(dot).child(label));
        i += 1;
    }
    root = root.child(rows);
    if description.len > 0 {
        root = root.child(form_hint(ui, description));
    }
    return root, changed;
}

fn render_segmented_control(
    ui: kui_ui::Ui&,
    id_prefix: const u8[:],
    options: const FormOption[:],
    selected_idx: i64&,
    capsule: bool = false,
    title: const u8[:] = "",
    description: const u8[:] = "",
) -> kui_ui::El, bool {
    let p = paint_get();
    let r = if capsule { 9999.0 } else { surface_radius() };
    let base = kui_ui::eid_hash(id_prefix);
    let pos, changed = single_choice(ui, base, options, selected_idx);
    let active = choice_tab(options, selected_idx);
    var track = kui_ui::div(ui).id_u64(base).role(kgpui::Role.RadioGroup)
        .aria_label(if title.len > 0 { title } else { id_prefix })
        .relative().w_full().max_w(222.0).h(44.0).flex_none().flex_row().items_center().gap(2.0)
        .p(4.0).rounded(r).bg(p.tray);
    if options.len > 0 {
        let n: f32 = options.len;
        let left_frac = kui_ui::clampf(pos / n, 0.0, max(0.0, 1.0 - 1.0 / n));
        var ind_wrap = kui_ui::div(ui)
            .absolute()
            .top(4.0)
            .right(4.0)
            .bottom(4.0)
            .left(4.0)
            .flex_row();
        if left_frac > 0.0001 {
            ind_wrap = ind_wrap.child(kui_ui::div(ui).w_pct(left_frac).h_full().flex_none());
        }
        ind_wrap = ind_wrap.child(
            kui_ui::div(ui)
                .w_pct(1.0 / n)
                .h_full()
                .flex_none()
                .rounded(r)
                .bg(p.panel)
                .shadow_sm()
        );
        track = track.child(ind_wrap);
    }
    var i: i64 = 0;
    while i < options.len {
        let item = choice_item(ui, kui_ui::eid_index(base, i), options[i], selected_idx == i, active == i)
            .flex_1().min_w_0().h(36.0).rounded(r).justify_center()
            .child(kui_ui::text_el(ui, options[i].label).whitespace_nowrap());
        track = track.child(item);
        i += 1;
    }
    if description.len > 0 {
        let wrap = form_col(ui, 8.0)
            .w_full()
            .max_w(222.0)
            .child(track)
            .child(form_hint(ui, description));
        return wrap, changed;
    }
    return track, changed;
}

fn render_chip_group(
    ui: kui_ui::Ui&,
    id_prefix: const u8[:],
    options: const FormOption[:],
    selected_mask: u64&,
) -> kui_ui::El, bool {
    let p = paint_get();
    let r = surface_radius();
    var changed = false;
    var row = kui_ui::div(ui).flex_row().flex_wrap().gap(8.0);
    var i: i64 = 0;
    while i < options.len {
        let opt = options[i];
        let bit: u64 = 1 << ((i % 63) as u64);
        let is_sel = (selected_mask & bit) != 0;
        let item_id = kui_ui::eid_index(kui_ui::eid_hash(id_prefix), i);
        if !opt.disabled && ui.was_clicked(item_id) {
            selected_mask ^= bit;
            changed = true;
        }
        let chip = kui_ui::div(ui)
            .id_u64(item_id)
            .role(kgpui::Role.Button)
            .aria_label(opt.label)
            .tab_index(0)
            .h(34.0)
            .px_pad(12.0)
            .flex_row()
            .items_center()
            .gap(6.0)
            .rounded(r)
            .bg(if is_sel { p.bright } else { p.panel })
            .border_1()
            .border_color(if is_sel { p.bright } else { p.line })
            .cursor_pointer()
            .focus_ring(p.focus)
            .when(is_sel) { it.child(glyph_icon(ui, Glyph.Check, 13.0, p.inverse)) }
            .child(
                kui_ui::text_el(ui, opt.label)
                    .text_size(13.0)
                    .font_medium()
                    .text_color(if is_sel { p.inverse } else { p.ink })
                    .whitespace_nowrap()
            );
        row = row.child(chip);
        i += 1;
    }
    return row, changed;
}

// --- Full 1:1 FormChoices Primitive (RadioList, Segmented, Chips, MultiList) ---

struct ChoiceSlot {
    key_hash: u64 = 0,
    selected: bool = false,
    mark: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
}

struct FormChoices {
    id_str: const u8[:],
    label: const u8[:],
    arrangement: ChoiceArrangement = ChoiceArrangement.RadioList,
    active: i64 = 0,
    open: bool = false,
    offset: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    has_offset: bool = false,
    popup: FormReveal = FormReveal {},
    search: Editor = Editor { id: 0, .. },
    one_chip: bool = false,
    expanded: bool = false,
    limit: i64 = 6,
    description: const u8[:] = "",
    slots: ChoiceSlot[>..] = [],
}

fn form_choices_base_id(id: const u8[:]) -> u64 {
    kui_ui::eid_hash(id)
}

fn form_choices_option_id(id: const u8[:], idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_hash(id), idx)
}

fn form_choices_trigger_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "open")
}

fn form_choices_anchor_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "anchor")
}

fn form_choices_clear_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "clear")
}

fn form_choices_chevron_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "chevron")
}

fn form_choices_search_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "search")
}

fn form_choices_more_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "more")
}

fn form_choices_chip_id(id: const u8[:], idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "selected-value"), idx)
}

fn form_choices_new(
    id: const u8[:],
    label: const u8[:],
    arrangement: ChoiceArrangement = ChoiceArrangement.RadioList,
) -> FormChoices {
    let base = kui_ui::eid_hash(id);
    let search = Editor {
        id: kui_ui::eid_child(base, "search"),
        mode: InputMode.Combobox,
        placeholder: "",
        ..
    };
    FormChoices {
        id_str: id,
        label: label,
        arrangement: arrangement,
        active: 0,
        open: false,
        offset: kui_ui::slide_snappy(0.0),
        has_offset: false,
        popup: form_reveal_new(false, kui_ui::eid_child(base, "popup")),
        search: search,
        one_chip: false,
        expanded: false,
        limit: 6,
        description: "",
        slots: [],
    }
}

fn form_choices_is_single(fc: const FormChoices&) -> bool {
    (fc.arrangement == ChoiceArrangement.Chips && fc.one_chip)
        || fc.arrangement == ChoiceArrangement.RadioList
        || fc.arrangement == ChoiceArrangement.Segmented
}

fn form_choices_sync(fc: FormChoices&, options: const FormOption[:]) {
    var same = fc.slots.len == options.len;
    if same {
        var i: i64 = 0;
        while i < options.len {
            if fc.slots[i].key_hash != kui_ui::eid_hash(options[i].value) {
                same = false;
                break;
            }
            i += 1;
        }
    }
    if same { return; }

    var prev_sel: u64[>..] = [];
    var pi: i64 = 0;
    while pi < fc.slots.len {
        if fc.slots[pi].selected {
            prev_sel.push(fc.slots[pi].key_hash);
        }
        pi += 1;
    }

    let n = options.len;
    fc.slots.resize(n, ChoiceSlot {});

    let single = form_choices_is_single(fc);
    var picked_any = false;
    var i: i64 = 0;
    while i < n {
        let h = kui_ui::eid_hash(options[i].value);
        var matched = false;
        var k: i64 = 0;
        while k < prev_sel.len {
            if prev_sel[k] == h {
                matched = true;
                break;
            }
            k += 1;
        }
        let on = matched && !options[i].disabled && (!single || !picked_any);
        fc.slots[i] = ChoiceSlot {
            key_hash: h,
            selected: on,
            mark: kui_ui::slide_snappy(if on { 1.0 } else { 0.0 }),
        };
        if on {
            picked_any = true;
            if single {
                fc.active = i;
                fc.offset.reset(i);
                fc.has_offset = true;
            }
        }
        i += 1;
    }
    if fc.active >= n {
        fc.active = 0;
    }
}

fn set_selected_keys(fc: FormChoices&, options: const FormOption[:], keys: const (const u8[:])[:]) {
    let n = options.len;
    fc.slots.resize(n, ChoiceSlot {});
    fc.has_offset = false;

    let single = form_choices_is_single(fc);
    var picked = false;
    var i: i64 = 0;
    while i < n {
        var wanted = false;
        if !options[i].disabled && (!single || !picked) {
            var k: i64 = 0;
            while k < keys.len {
                if options[i].value == keys[k] {
                    wanted = true;
                    break;
                }
                k += 1;
            }
        }
        fc.slots[i] = ChoiceSlot {
            key_hash: kui_ui::eid_hash(options[i].value),
            selected: wanted,
            mark: kui_ui::slide_snappy(if wanted { 1.0 } else { 0.0 }),
        };
        if wanted {
            picked = true;
            fc.active = i;
            fc.offset.reset(i);
            fc.has_offset = true;
        }
        i += 1;
    }
}

fn selected_indices(fc: const FormChoices&) -> i64[>..] {
    var out: i64[>..] = [];
    var i: i64 = 0;
    while i < fc.slots.len {
        if fc.slots[i].selected { out.push(i); }
        i += 1;
    }
    out
}

fn form_choices_selected_count(fc: const FormChoices&) -> i64 {
    var n: i64 = 0;
    var i: i64 = 0;
    while i < fc.slots.len {
        if fc.slots[i].selected { n += 1; }
        i += 1;
    }
    n
}

fn clear(fc: FormChoices&) -> bool {
    var any = false;
    var i: i64 = 0;
    while i < fc.slots.len {
        if fc.slots[i].selected {
            fc.slots[i].selected = false;
            any = true;
        }
        i += 1;
    }
    fc.has_offset = false;
    any
}

fn with_description(fc: FormChoices&, desc: const u8[:]) -> FormChoices& {
    fc.description = desc;
    return fc;
}

fn with_visible_limit(fc: FormChoices&, limit: i64) -> FormChoices& {
    fc.limit = max(1, limit);
    return fc;
}

fn set_multiple(fc: FormChoices&, multiple: bool) -> bool {
    fc.one_chip = !multiple;
    var changed = false;
    if fc.one_chip {
        var found_first = false;
        var i: i64 = 0;
        while i < fc.slots.len {
            if fc.slots[i].selected {
                if !found_first {
                    found_first = true;
                    fc.active = i;
                } else {
                    fc.slots[i].selected = false;
                    changed = true;
                }
            }
            i += 1;
        }
    }
    changed
}

fn with_multiple(fc: FormChoices&, multiple: bool) -> FormChoices& {
    let _ = fc.set_multiple(multiple);
    return fc;
}

fn form_choices_visible(fc: const FormChoices&, options: const FormOption[:], out: i64[>..]&) {
    out.resize(0);
    let is_multi = fc.arrangement == ChoiceArrangement.MultiList;
    let is_chips = fc.arrangement == ChoiceArrangement.Chips;
    let q: const u8[:] = if is_multi { fc.search.text_value() } else { "" };
    var i: i64 = 0;
    while i < options.len {
        if options[i].disabled {
            i += 1;
            continue;
        }
        if is_multi && !choices_contains_ci(options[i].label, q) {
            i += 1;
            continue;
        }
        if is_chips && !fc.expanded && i >= fc.limit {
            i += 1;
            continue;
        }
        out.push(i);
        i += 1;
    }
}

fn form_choices_pick(fc: FormChoices&, options: const FormOption[:], idx: i64, rm: bool) -> bool {
    if idx < 0 || idx >= options.len || options[idx].disabled { return false; }
    let single = form_choices_is_single(fc);
    if single && idx < fc.slots.len && fc.slots[idx].selected {
        return false;
    }
    if single {
        var j: i64 = 0;
        while j < fc.slots.len {
            fc.slots[j].selected = false;
            j += 1;
        }
        fc.slots[idx].selected = true;
        if !fc.has_offset {
            fc.offset.reset(idx);
            fc.has_offset = true;
        } else {
            fc.offset.duration(idx, 0.42, rm);
        }
    } else {
        fc.slots[idx].selected = !fc.slots[idx].selected;
    }
    fc.active = idx;
    true
}

fn form_choices_step(
    fc: FormChoices&,
    ui: kui_ui::Ui&,
    base: u64,
    options: const FormOption[:],
    delta: i64,
    rm: bool,
) -> bool {
    var ids: i64[>..] = [];
    form_choices_visible(fc, options, ids);
    if ids.len == 0 { return false; }
    var pos: i64 = 0;
    var k: i64 = 0;
    while k < ids.len {
        if ids[k] == fc.active {
            pos = k;
            break;
        }
        k += 1;
    }
    let next_pos = (pos + delta + ids.len) % ids.len;
    let next_idx = ids[next_pos];
    fc.active = next_idx;
    var changed = false;
    if form_choices_is_single(fc) {
        changed = form_choices_pick(fc, options, next_idx, rm);
    }
    if fc.arrangement != ChoiceArrangement.MultiList {
        ui.set_focus(kui_ui::eid_index(base, next_idx), true);
    }
    changed
}

fn form_choices_render(
    fc: FormChoices&,
    ui: kui_ui::Ui&,
    options: const FormOption[:],
) -> kui_ui::El, bool {
    let p = paint_get();
    let r = surface_radius();
    let rm = disabled_motion() || ui.reduced_motion;
    let style = fc.arrangement;
    let single = form_choices_is_single(fc);

    let base = kui_ui::eid_hash(fc.id_str);
    let anchor_id = kui_ui::eid_child(base, "anchor");
    let trig_id = kui_ui::eid_child(base, "open");
    let clear_id = kui_ui::eid_child(base, "clear");
    let chev_id = kui_ui::eid_child(base, "chevron");
    let more_id = kui_ui::eid_child(base, "more");
    if fc.search.id == 0 {
        fc.search.id = kui_ui::eid_child(base, "search");
        fc.search.mode = InputMode.Combobox;
    }
    if fc.popup.panel_id == 0 {
        fc.popup = form_reveal_new(fc.open, kui_ui::eid_child(base, "popup"));
    }
    fc.popup.bind_anchor(anchor_id);

    form_choices_sync(fc, options);

    var changed = false;
    let was_open = fc.open;

    // --- Event handling ---
    if style == ChoiceArrangement.MultiList {
        let sel_before = form_choices_selected_count(fc);
        let clear_clicked = sel_before > 0 && ui.was_clicked(clear_id);
        var chip_clicked = false;
        var chi: i64 = 0;
        while chi < options.len {
            if ui.was_clicked(form_choices_chip_id(fc.id_str, chi)) {
                chip_clicked = true;
                break;
            }
            chi += 1;
        }
        let toggle_clicked = ui.was_clicked(trig_id) || ui.was_clicked(chev_id) || chip_clicked;

        if clear_clicked {
            if fc.clear() { changed = true; }
        } else if toggle_clicked {
            if was_open {
                fc.open = false;
                ui.set_focus(trig_id, ui.click_from_keyboard);
            } else {
                fc.open = true;
                fc.search.set_text("");
                var vis_open: i64[>..] = [];
                form_choices_visible(fc, options, vis_open);
                fc.active = if vis_open.len > 0 { vis_open[0] } else { 0 };
                ui.set_focus(fc.search.id, ui.click_from_keyboard);
                fc.search.was_focused = true;
            }
        } else if was_open {
            // Check clicks on visible enabled options first
            var vis_now: i64[>..] = [];
            form_choices_visible(fc, options, vis_now);
            var clicked_opt: i64 = -1;
            var vi: i64 = 0;
            while vi < vis_now.len {
                let idx = vis_now[vi];
                if ui.was_clicked(kui_ui::eid_index(base, idx)) {
                    clicked_opt = idx;
                    break;
                }
                vi += 1;
            }

            let anchor_b = ui.bounds_of(anchor_id);
            let panel_b = ui.bounds_of(fc.popup.panel_id);
            let has_bounds = (anchor_b.size.width > 0.0 || anchor_b.size.height > 0.0)
                || (panel_b.size.width > 0.0 || panel_b.size.height > 0.0);
            let outside_down = has_bounds && ui.mouse_down_outside2(anchor_b, panel_b);

            if clicked_opt >= 0 {
                if form_choices_pick(fc, options, clicked_opt, rm) { changed = true; }
            } else if outside_down {
                fc.open = false;
            } else {
                let ed_ev = fc.search.handle_input(ui);
                if ed_ev == EditEvent.Cancelled || ui.key_pressed_named("Escape") {
                    fc.open = false;
                    ui.set_focus(trig_id, true);
                } else if ed_ev == EditEvent.Changed {
                    var vis_after: i64[>..] = [];
                    form_choices_visible(fc, options, vis_after);
                    fc.active = if vis_after.len > 0 { vis_after[0] } else { 0 };
                } else if ed_ev == EditEvent.Submitted {
                    // Only toggle if fc.active is currently visible & enabled
                    var in_vis = false;
                    var ck: i64 = 0;
                    while ck < vis_now.len {
                        if vis_now[ck] == fc.active { in_vis = true; break; }
                        ck += 1;
                    }
                    if in_vis && form_choices_pick(fc, options, fc.active, rm) {
                        changed = true;
                    }
                } else if ed_ev == EditEvent.NavigateDown {
                    let _ = form_choices_step(fc, ui, base, options, 1, rm);
                } else if ed_ev == EditEvent.NavigateUp {
                    let _ = form_choices_step(fc, ui, base, options, -1, rm);
                } else if !ui.is_focused(fc.search.id) {
                    if ui.key_pressed_named("Down") || ui.key_pressed_named("Right") {
                        let _ = form_choices_step(fc, ui, base, options, 1, rm);
                    } else if ui.key_pressed_named("Up") || ui.key_pressed_named("Left") {
                        let _ = form_choices_step(fc, ui, base, options, -1, rm);
                    }
                }
            }
        }
    } else {
        // RadioList, Segmented, Chips
        if style == ChoiceArrangement.Chips && options.len > fc.limit && ui.was_clicked(more_id) {
            fc.expanded = !fc.expanded;
        }
        var focused_idx: i64 = -1;
        var i: i64 = 0;
        while i < options.len {
            if style == ChoiceArrangement.Chips && !fc.expanded && i >= fc.limit {
                i += 1;
                continue;
            }
            if !options[i].disabled {
                let oid = kui_ui::eid_index(base, i);
                if ui.was_clicked(oid) {
                    if form_choices_pick(fc, options, i, rm) { changed = true; }
                }
                if ui.is_focused(oid) {
                    focused_idx = i;
                }
            }
            i += 1;
        }
        if focused_idx >= 0 {
            fc.active = focused_idx;
            if ui.key_pressed_named("Down") || ui.key_pressed_named("Right") {
                if form_choices_step(fc, ui, base, options, 1, rm) { changed = true; }
            } else if ui.key_pressed_named("Up") || ui.key_pressed_named("Left") {
                if form_choices_step(fc, ui, base, options, -1, rm) { changed = true; }
            }
        }
    }

    // --- Sample springs ---
    let pos, pos_moving = fc.offset.value(rm);
    if pos_moving { ui.request_animation_frame(); }

    let popup_t = if style == ChoiceArrangement.MultiList {
        fc.popup.sample(ui, fc.open, 0.26, 0.12)
    } else {
        0.0
    };

    let mark_dur: f32 = if style == ChoiceArrangement.MultiList { 0.40 } else { 0.26 };
    var mark_vals: f32[>..] = [];
    mark_vals.resize(options.len, 0.0);
    var mi: i64 = 0;
    while mi < options.len {
        let target: f32 = if fc.slots[mi].selected { 1.0 } else { 0.0 };
        fc.slots[mi].mark.duration(target, mark_dur, rm);
        let mv, m_active = fc.slots[mi].mark.value(rm);
        if m_active { ui.request_animation_frame(); }
        mark_vals[mi] = kui_ui::clamp01(mv);
        mi += 1;
    }

    let sel_count = form_choices_selected_count(fc);

    // --- Root section ---
    var root = match style {
        MultiList => form_section(ui, 538.0),
        RadioList => form_section(ui, 380.0),
        Chips => form_section(ui, 520.0),
        Segmented => form_col(ui, 8.0)
            .w_full()
            .max_w(222.0)
            .text_size(14.0)
            .line_height(20.0)
            .text_color(p.ink),
        _ => form_section(ui, 380.0),
    };
    root = root.id_u64(base);

    if (style == ChoiceArrangement.MultiList || style == ChoiceArrangement.RadioList) && fc.label.len > 0 {
        root = root.child(kui_ui::text_el(ui, fc.label).text_size(14.0).line_height(20.0).text_color(p.ink));
    }

    // --- MultiList trigger field ---
    if style == ChoiceArrangement.MultiList {
        var chips = form_row(ui, 4.0)
            .relative()
            .min_h(24.0)
            .flex_wrap()
            .flex_1();
        var last_chip_opacity: f32 = 0.0;
        var ci: i64 = 0;
        while ci < options.len {
            let t = mark_vals[ci];
            if t <= 0.0 {
                ci += 1;
                continue;
            }
            if t > last_chip_opacity { last_chip_opacity = t; }
            let item = options[ci];
            let chip_w = min(ceil(label_advance(item.label, 12.0) + 16.0), 144.0);
            // Reveal the measured face without shrinking its 8px corners or text padding.
            let chip = kui_ui::div(ui)
                .id_u64(form_choices_chip_id(fc.id_str, ci))
                .flex_none()
                .flex_row()
                .items_center()
                .w(chip_w)
                .h(24.0)
                .px_pad(8.0)
                .rounded(r)
                .bg(p.hover)
                .text_size(12.0)
                .line_height(16.0)
                .font_weight(kui_ui::FontWeight.Regular)
                .text_color(p.ink)
                .child(
                    kui_ui::div(ui)
                        .min_w_0()
                        .flex_1()
                        .child(
                            kui_ui::text_el(ui, item.label)
                                .text_size(12.0)
                                .line_height(16.0)
                                .font_weight(kui_ui::FontWeight.Regular)
                                .truncate()
                        )
                );
            chips = chips.child(
                kui_ui::div(ui)
                    .flex_row()
                    .flex_none()
                    .w(chip_w * t)
                    .overflow_hidden()
                    .opacity(t)
                    .child(chip)
            );
            ci += 1;
        }
        if sel_count == 0 {
            chips = chips.child(
                form_hint(ui, tr(ui, "Select…", "请选择…"))
                    .absolute()
                    .left(0.0)
                    .opacity(1.0 - last_chip_opacity)
            );
        }

        var display = face(ui, "", fc.label, 42.0, r, Tone.Clear)
            .id_u64(trig_id)
            .expanded(fc.open)
            .justify_start()
            .flex_1()
            .min_w_0()
            .min_h(42.0)
            .py_pad(4.0)
            .child(chips);
        // Allow wrapped chips to grow the trigger height automatically (matches Rust `.h_auto()`).
        ui.nodes[display.idx].style.height = kui_ui::SizeSpec.Auto;

        var outer_row = form_row(ui, 2.0)
            .id_u64(anchor_id)
            .px_pad(9.0)
            .min_h(44.0)
            .relative()
            .rounded(r)
            .bg(p.panel)
            .border_1()
            .border_color(p.line)
            .child(display);
        if sel_count > 0 {
            outer_row = outer_row.child(
                form_glyph(ui, clear_id, tr(ui, "Clear selections", "清除选择"), Glyph.Close)
                    .size(22.0)
            );
        }
        outer_row = outer_row.child(
            form_glyph(ui, chev_id, tr(ui, "Show options", "展开选项"), Glyph.Down)
                .size(22.0)
                .tab_index(-1)
        );
        root = root.child(outer_row);

        if !fc.open && popup_t <= 0.0 {
            if fc.description.len > 0 {
                root = root.child(form_hint(ui, fc.description));
            }
            return root, changed;
        }
    }

    // --- Options container ---
    var options_el = match style {
        RadioList => form_col(ui, 4.0).relative().w_full(),
        MultiList => form_panel(ui)
            .gap(2.0)
            .w_full()
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .h(36.0)
                    .p(6.0)
                    .flex_row()
                    .items_center()
                    .child(
                        input_line(
                            ui,
                            fc.search,
                            tr(ui, "Search options…", "搜索选项…"),
                            14.0,
                            24.0,
                            p.ink,
                            p.faint,
                            p.focus.opacity(0.22),
                        ).aria_label(tr(ui, "Filter options", "筛选选项"))
                    )
            ),
        Chips => form_row(ui, 6.0).flex_wrap().w_full(),
        Segmented => form_row(ui, 2.0)
            .relative()
            .w_full()
            .p(4.0)
            .rounded(r)
            .bg(p.tray),
        _ => form_col(ui, 4.0).relative().w_full(),
    };

    if style == ChoiceArrangement.Segmented && options.len > 0 {
        let n: f32 = options.len;
        let left_frac = kui_ui::clampf(pos / n, 0.0, max(0.0, 1.0 - 1.0 / n));
        var ind_wrap = kui_ui::div(ui)
            .absolute()
            .top(4.0)
            .right(4.0)
            .bottom(4.0)
            .left(4.0)
            .flex_row();
        if left_frac > 0.0001 {
            ind_wrap = ind_wrap.child(kui_ui::div(ui).w_pct(left_frac).h_full().flex_none());
        }
        ind_wrap = ind_wrap.child(
            kui_ui::div(ui)
                .w_pct(1.0 / n)
                .h_full()
                .flex_none()
                .rounded(r)
                .bg(p.panel)
                .shadow_sm()
        );
        options_el = options_el.child(ind_wrap);
    }

    if style == ChoiceArrangement.RadioList && sel_count > 0 {
        options_el = options_el.child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .right(0.0)
                .top(64.0 * pos)
                .h(60.0)
                .rounded(r)
                .bg(p.hover)
                .border_1()
                .border_color(p.faint)
        );
    }

    // Determine roving tab index for single-select modes.
    var tab_idx = choice_tab(options, fc.active);
    if single && tab_idx < 0 {
        var fi: i64 = 0;
        while fi < options.len {
            if !options[fi].disabled { tab_idx = fi; break; }
            fi += 1;
        }
    }

    let q_multi: const u8[:] = if style == ChoiceArrangement.MultiList { fc.search.text_value() } else { "" };
    var i: i64 = 0;
    while i < options.len {
        let o = options[i];
        if (style == ChoiceArrangement.MultiList && !choices_contains_ci(o.label, q_multi))
            || (style == ChoiceArrangement.Chips && !fc.expanded && i >= fc.limit)
        {
            i += 1;
            continue;
        }
        let oid = kui_ui::eid_index(base, i);
        let on = fc.slots[i].selected;
        let val = mark_vals[i];
        let is_tab = !o.disabled && (!single || i == tab_idx);
        var item_el = face(
            ui,
            "",
            o.label,
            if style == ChoiceArrangement.RadioList { 60.0 } else { 36.0 },
            r,
            Tone.Clear,
        )
            .id_u64(oid)
            .tab_index(if is_tab { 0 } else { -1 })
            .disabled(o.disabled)
            .aria_toggled(if on { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .text_color(if on { p.ink } else { p.secondary });

        match style {
            RadioList => {
                var text_col = form_col(ui, 1.0)
                    .flex_1()
                    .child(kui_ui::text_el(ui, o.label).text_size(14.0));
                if o.description.len > 0 {
                    text_col = text_col.child(form_hint(ui, o.description));
                }
                item_el = item_el
                    .role(kgpui::Role.RadioButton)
                    .w_full()
                    .border_1()
                    .border_color(p.line.opacity(1.0 - val))
                    .rounded(r)
                    .justify_start()
                    .px_pad(12.0)
                    .gap(10.0)
                    .hover_bg(p.hover.opacity(0.4))
                    .child(
                        kui_ui::div(ui)
                            .size(18.0)
                            .flex_none()
                            .rounded_full()
                            .border_1()
                            .border_color(if on { p.bright } else { p.faint })
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .child(
                                kui_ui::div(ui)
                                    .size(10.0 * (0.4 + 0.6 * val))
                                    .bg(p.bright.opacity(val))
                                    .rounded_full()
                            )
                    )
                    .child(text_col);
            },
            Segmented => {
                item_el = item_el
                    .flex_1()
                    .min_w_0()
                    .child(kui_ui::text_el(ui, o.label).text_size(14.0).whitespace_nowrap());
            },
            Chips => {
                item_el = item_el
                    .px_pad(12.0)
                    .border_1()
                    .border_color(if on { p.bright } else { p.line })
                    .bg(p.panel.blend(p.bright.opacity(val)))
                    .text_color(if on { p.inverse } else { p.secondary })
                    .gap(0.0)
                    .child(
                        kui_ui::div(ui)
                            .w(17.0 * val)
                            .flex_none()
                            .overflow_hidden()
                            .flex_row()
                            .items_center()
                            .child(check_stroke(ui, val, 0.0, 14.0, p.inverse))
                    )
                    .child(kui_ui::text_el(ui, o.label).text_size(14.0).whitespace_nowrap());
            },
            MultiList => {
                item_el = item_el
                    .role(kgpui::Role.ListBoxOption)
                    .w_full()
                    .justify_between()
                    .px_pad(8.0)
                    .bg(if i == fc.active { p.hover } else { p.panel })
                    .hover_bg(p.hover.opacity(0.4))
                    .child(kui_ui::text_el(ui, o.label).text_size(14.0))
                    .child(check_stroke(ui, val, 0.0, 16.0, p.ink.opacity(val)));
            },
            _ => {
                item_el = item_el.child(kui_ui::text_el(ui, o.label).text_size(14.0));
            },
        }

        if o.disabled {
            item_el = item_el.opacity(0.45).cursor(kgpui::CursorStyle.Arrow);
        }
        options_el = options_el.child(item_el);
        i += 1;
    }

    if style == ChoiceArrangement.Chips && options.len > fc.limit {
        var more_buf: u8[>..] = [];
        if fc.expanded {
            more_buf.append(tr(ui, "Show less", "收起"));
        } else {
            format(more_buf, "+", options.len - fc.limit, " ", tr(ui, "more", "更多"));
        }
        options_el = options_el.child(form_button(ui, more_id, more_buf));
    }

    if style == ChoiceArrangement.MultiList {
        let rb = ui.bounds_of(base);
        let p_origin = if rb.size.width > 0.0 || rb.size.height > 0.0 {
            rb.origin
        } else {
            kgpui::Point { x: -1000000.0, y: -1000000.0 }
        };
        let pop = form_reveal_popup(fc.popup, ui, options_el, popup_t, fc.open, 0.0, 200.0, 6.0, p_origin);
        root = root.child(pop);
    } else {
        root = root.child(options_el);
    }

    if fc.description.len > 0 {
        root = root.child(form_hint(ui, fc.description));
    }
    return root, changed;
}
