// MorphSelect — A compact selection surface that morphs in place into a grouped,
// searchable floating option list with spring highlight tracking, full keyboard navigation,
// outside-click dismissal, typeahead, and directional value swap.
// Source-to-source pure-K port of KUI registry/src/components/morph_select.rs
// and apps/story/src/extra_story/inputs.rs (MorphSelectExample).

namespace kui_morph_select;

import std;
import math;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.editor;
import primitives.glyph;

let TRIGGER_HEIGHT: f32 = 44.0;
let OPTION_HEIGHT: f32 = 36.0;
let OPTION_GAP: f32 = 2.0;
let GROUP_LABEL_HEIGHT: f32 = 28.0;
let MAX_LIST_HEIGHT: f32 = 296.0;

struct MorphOption {
    value: const u8[:],
    label: const u8[:],
    detail: const u8[:] = "",
    group: const u8[:] = "",
    keywords: const u8[:] = "",
    disabled: bool = false,
}

struct MorphSelectionChanged {
    value: const u8[:] = "",
    index: i64 = -1,
    changed: bool = false,
}

struct MorphSelect {
    id_str: const u8[:],
    label: const u8[:],
    placeholder: const u8[:],
    selected: i64 = -1,
    prev_selected: i64 = -1,
    active_row: i64 = -1,
    open: bool = false,
    searchable: bool = false,
    has_explicit_searchable: bool = false,
    disabled: bool = false,
    panel_width: f32 = 272.0,
    swap_dir: f32 = 1.0,
    editor: kui::Editor,
    typeahead: u8[..32] = [],
    type_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    just_opened: bool = false,
    reveal_active: bool = false,
}

fn ascii_lower(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    var i: i64 = 0;
    while i <= hay.len - needle.len {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if ascii_lower(hay[i + j]) != ascii_lower(needle[j]) {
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

fn starts_with_ci(hay: const u8[:], prefix: const u8[:]) -> bool {
    if prefix.len == 0 { return true; }
    if prefix.len > hay.len { return false; }
    var j: i64 = 0;
    while j < prefix.len {
        if ascii_lower(hay[j]) != ascii_lower(prefix[j]) { return false; }
        j += 1;
    }
    true
}

fn keyword_starts_with_ci(keywords: const u8[:], prefix: const u8[:]) -> bool {
    if keywords.len == 0 || prefix.len == 0 { return false; }
    var i: i64 = 0;
    while i < keywords.len {
        while i < keywords.len && (keywords[i] == ' ' || keywords[i] == ',') { i += 1; }
        let start = i;
        while i < keywords.len && keywords[i] != ' ' && keywords[i] != ',' { i += 1; }
        if i > start && starts_with_ci(keywords[start..i], prefix) { return true; }
    }
    false
}

fn option_matches(opt: MorphOption, query: const u8[:]) -> bool {
    if query.len == 0 { return true; }
    contains_ci(opt.label, query)
        || contains_ci(opt.detail, query)
        || contains_ci(opt.group, query)
        || contains_ci(opt.keywords, query)
}

fn new(
    id: const u8[:],
    label: const u8[:],
    searchable: bool = false,
    panel_width: f32 = 272.0,
    search_ph: const u8[:] = "Search options",
) -> MorphSelect {
    let ed_id = str(id, "-ed");
    let ed = kui::editor_new(ed_id, kui::InputMode.Combobox, search_ph);
    MorphSelect {
        id_str: id,
        label: label,
        placeholder: "Select",
        selected: -1,
        prev_selected: -1,
        active_row: -1,
        open: false,
        searchable: searchable,
        has_explicit_searchable: true,
        disabled: false,
        panel_width: kui_ui::clampf(panel_width, 180.0, 360.0),
        swap_dir: 1.0,
        editor: ed,
        typeahead: [],
        type_clock: kui_ui::phase_clock_new(),
        just_opened: false,
        reveal_active: false,
    }
}

fn with_disabled(ms: MorphSelect, d: bool) -> MorphSelect {
    MorphSelect { disabled: d, ..ms }
}

fn with_placeholder(ms: MorphSelect, ph: const u8[:]) -> MorphSelect {
    MorphSelect { placeholder: ph, ..ms }
}

fn with_panel_width(ms: MorphSelect, w: f32) -> MorphSelect {
    MorphSelect { panel_width: kui_ui::clampf(w, 180.0, 360.0), ..ms }
}

fn with_searchable(ms: MorphSelect, s: bool) -> MorphSelect {
    MorphSelect { searchable: s, has_explicit_searchable: true, ..ms }
}

fn with_value(ms: MorphSelect, options: const MorphOption[:], val: const u8[:]) -> MorphSelect {
    var out = ms;
    var i: i64 = 0;
    while i < options.len {
        if options[i].value == val {
            out.selected = i;
            out.prev_selected = i;
            out.active_row = i;
            break;
        }
        i += 1;
    }
    out
}

fn value(ms: const MorphSelect&, options: const MorphOption[:]) -> const u8[:] {
    if ms.selected >= 0 && ms.selected < options.len { return options[ms.selected].value; }
    ""
}

fn set_value(ms: MorphSelect&, options: const MorphOption[:], val: const u8[:]) {
    var i: i64 = 0;
    while i < options.len {
        if options[i].value == val {
            ms.prev_selected = ms.selected;
            ms.selected = i;
            ms.active_row = i;
            return;
        }
        i += 1;
    }
}

fn compute_offsets(visible: const i64[:], options: const MorphOption[:]) -> f32[>..], f32 {
    var offs: f32[>..] = [];
    var y: f32 = 0.0;
    var prev_idx: i64 = -1;
    var row: i64 = 0;
    while row < visible.len {
        let cur_i = visible[row];
        let opt = options[cur_i];
        let group_changed = prev_idx < 0 || options[prev_idx].group != opt.group;
        if opt.group.len > 0 && group_changed {
            if prev_idx >= 0 { y += 4.0; }
            y += GROUP_LABEL_HEIGHT + OPTION_GAP;
        }
        prev_idx = cur_i;
        offs.push(y);
        y += OPTION_HEIGHT;
        if row + 1 < visible.len { y += OPTION_GAP; }
        row += 1;
    }
    return offs, max(OPTION_HEIGHT, y);
}

fn first_enabled_visible(visible: const i64[:], options: const MorphOption[:], from_end: bool) -> i64 {
    if from_end {
        var r = visible.len - 1;
        while r >= 0 {
            if !options[visible[r]].disabled { return visible[r]; }
            r -= 1;
        }
    } else {
        var r: i64 = 0;
        while r < visible.len {
            if !options[visible[r]].disabled { return visible[r]; }
            r += 1;
        }
    }
    -1
}

fn step_enabled(visible: const i64[:], options: const MorphOption[:], cur_active: i64, delta: i64) -> i64 {
    var enabled: i64[>..] = [];
    var r: i64 = 0;
    while r < visible.len {
        if !options[visible[r]].disabled { enabled.push(visible[r]); }
        r += 1;
    }
    if enabled.len == 0 { return -1; }
    var pos: i64 = 0;
    var k: i64 = 0;
    while k < enabled.len {
        if enabled[k] == cur_active { pos = k; break; }
        k += 1;
    }
    let n = enabled.len;
    let next = ((pos + delta) % n + n) % n;
    enabled[next]
}

fn open_select(ms: MorphSelect&, ui: kui_ui::Ui&, options: const MorphOption[:], is_searchable: bool, from_kb: bool) {
    if ms.disabled || ms.open { return; }
    ms.open = true;
    ms.just_opened = true;
    ms.reveal_active = true;
    ms.editor.set_text("");
    if ms.selected >= 0 && ms.selected < options.len && !options[ms.selected].disabled {
        ms.active_row = ms.selected;
    } else {
        var i: i64 = 0;
        ms.active_row = -1;
        while i < options.len {
            if !options[i].disabled { ms.active_row = i; break; }
            i += 1;
        }
    }
    if is_searchable { ui.set_focus(ms.editor.id, from_kb); }
}

fn choose_option(
    ms: MorphSelect&,
    ui: kui_ui::Ui&,
    options: const MorphOption[:],
    pick: i64,
    trig_id: u64,
    anim_id: u64,
    rm: bool,
    from_kb: bool,
) -> MorphSelectionChanged {
    var ev = MorphSelectionChanged {};
    if pick < 0 || pick >= options.len || options[pick].disabled { return ev; }
    if ms.selected != pick {
        ms.swap_dir = if ms.selected >= 0 && pick < ms.selected { -1.0 } else { 1.0 };
        ms.prev_selected = if ms.selected >= 0 { ms.selected } else { pick };
        ms.selected = pick;
        { let rs .= ui.state_of(anim_id); rs.clock.restart(rm); }
        ev = MorphSelectionChanged { value: options[pick].value, index: pick, changed: true };
    }
    ms.open = false;
    ms.editor.set_text("");
    ui.set_focus(trig_id, from_kb);
    ev
}

fn render(ms: MorphSelect&, ui: kui_ui::Ui&, options: const MorphOption[:]) -> kui_ui::El, MorphSelectionChanged {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(ms.id_str);
    let anchor_id = kui_ui::eid_child(base, "anchor");
    let trig_id = kui_ui::eid_child(base, "morph-trigger");
    let caret_id = kui_ui::eid_child(base, "morph-caret");
    let list_id = kui_ui::eid_child(base, "morph-options");
    let anim_id = kui_ui::eid_child(base, "anim");
    let hi_id = kui_ui::eid_child(base, "hi");

    let is_searchable = if ms.has_explicit_searchable { ms.searchable } else { options.len > 8 };
    var ev = MorphSelectionChanged {};

    // Click outside open panel closes immediately
    if ms.open {
        let surf_b = ui.bounds_of(base);
        if surf_b.size.width > 1.0 && ui.mouse_down_outside(surf_b) {
            ms.open = false;
            ms.editor.set_text("");
        }
    }

    if !ms.disabled {
        if ms.open && is_searchable && ui.was_clicked(caret_id) {
            ms.open = false;
            ms.editor.set_text("");
            ui.set_focus(trig_id, ui.was_clicked_keyboard(caret_id));
        } else if (!ms.open || !is_searchable) && ui.was_clicked(trig_id) {
            if ms.open {
                ms.open = false;
                ms.editor.set_text("");
            } else {
                ms.open_select(ui, options, is_searchable, ui.was_clicked_keyboard(trig_id));
            }
        }
    }

    var submitted = false;
    var ed_nav_up = false;
    var ed_nav_down = false;
    if ms.open && is_searchable && !ms.disabled {
        let ed_ev = ms.editor.handle_input(ui);
        if ed_ev == kui::EditEvent.Cancelled {
            ms.open = false;
            ms.editor.set_text("");
            ui.set_focus(trig_id, true);
        } else if ed_ev == kui::EditEvent.Submitted {
            submitted = true;
        } else if ed_ev == kui::EditEvent.NavigateUp {
            ed_nav_up = true;
        } else if ed_ev == kui::EditEvent.NavigateDown {
            ed_nav_down = true;
        }
    }

    let query = trim(ms.editor.text_value());
    var visible: i64[>..] = [];
    var oi: i64 = 0;
    while oi < options.len {
        if !is_searchable || option_matches(options[oi], query) {
            visible.push(oi);
        }
        oi += 1;
    }

    // Ensure active_row points to a visible enabled option if possible
    var active_pos: i64 = -1;
    var vr: i64 = 0;
    while vr < visible.len {
        if visible[vr] == ms.active_row && !options[visible[vr]].disabled {
            active_pos = vr;
            break;
        }
        vr += 1;
    }
    if active_pos < 0 && visible.len > 0 {
        let first_en = first_enabled_visible(visible, options, false);
        ms.active_row = first_en;
        vr = 0;
        while vr < visible.len {
            if visible[vr] == first_en { active_pos = vr; break; }
            vr += 1;
        }
    }

    // Comprehensive keyboard handling (closed trigger & open list/combobox)
    if !ms.disabled {
        let trig_focused = ui.is_focused(trig_id);
        let ed_focused = is_searchable && ui.is_focused(ms.editor.id);

        if ms.open && ed_nav_down && visible.len > 0 {
            ms.active_row = step_enabled(visible, options, ms.active_row, 1);
            ms.reveal_active = true;
        } else if ms.open && ed_nav_up && visible.len > 0 {
            ms.active_row = step_enabled(visible, options, ms.active_row, -1);
            ms.reveal_active = true;
        }

        if ms.open && submitted && ms.active_row >= 0 {
            ev = ms.choose_option(ui, options, ms.active_row, trig_id, anim_id, rm, true);
        } else {
            var ki: i64 = 0;
            while ki < ui.events.len {
                let kev = ui.events[ki];
                if kev.kind == kui_ui::UiEventKind.KeyDown {
                    let k = ui.event_key_name(kev);
                    if ms.open {
                        if k == "Escape" {
                            ms.open = false;
                            ms.editor.set_text("");
                            ui.set_focus(trig_id, true);
                        } else if k == "Tab" {
                            ms.open = false;
                            ms.editor.set_text("");
                        } else if ed_focused {
                            if k == "PageUp" {
                                ms.active_row = step_enabled(visible, options, ms.active_row, -8);
                                ms.reveal_active = true;
                            } else if k == "PageDown" {
                                ms.active_row = step_enabled(visible, options, ms.active_row, 8);
                                ms.reveal_active = true;
                            } else if (k == "Home" || k == "End") && ms.editor.text_value().len == 0 {
                                ms.active_row = first_enabled_visible(visible, options, k == "End");
                                ms.reveal_active = true;
                            } else if k == "Up" && kev.alt && ms.active_row >= 0 {
                                ev = ms.choose_option(ui, options, ms.active_row, trig_id, anim_id, rm, true);
                            }
                        } else {
                            if k == "Down" || k == "Right" {
                                ms.active_row = step_enabled(visible, options, ms.active_row, 1);
                                ms.reveal_active = true;
                            } else if k == "Up" || k == "Left" {
                                ms.active_row = step_enabled(visible, options, ms.active_row, -1);
                                ms.reveal_active = true;
                            } else if k == "PageUp" {
                                ms.active_row = step_enabled(visible, options, ms.active_row, -8);
                                ms.reveal_active = true;
                            } else if k == "PageDown" {
                                ms.active_row = step_enabled(visible, options, ms.active_row, 8);
                                ms.reveal_active = true;
                            } else if k == "Home" || k == "End" {
                                ms.active_row = first_enabled_visible(visible, options, k == "End");
                                ms.reveal_active = true;
                            } else if (k == "Return" || k == "Enter" || k == "Space" || k == " ") && ms.active_row >= 0 {
                                ev = ms.choose_option(ui, options, ms.active_row, trig_id, anim_id, rm, true);
                            } else if !is_searchable && k.len == 1 && !kev.ctrl && !kev.meta && !kev.alt && k[0] >= 33 && k[0] <= 126 {
                                if ms.type_clock.age(false) > 0.70 { ms.typeahead.resize(0); }
                                ms.type_clock.restart(false);
                                if ms.typeahead.len < 32 { ms.typeahead.push(ascii_lower(k[0])); }
                                var ti: i64 = 0;
                                while ti < visible.len {
                                    let idx = visible[ti];
                                    if !options[idx].disabled
                                        && (starts_with_ci(options[idx].label, ms.typeahead)
                                            || keyword_starts_with_ci(options[idx].keywords, ms.typeahead))
                                    {
                                        ms.active_row = idx;
                                        ms.reveal_active = true;
                                        break;
                                    }
                                    ti += 1;
                                }
                            }
                        }
                    } else if trig_focused {
                        if k == "Return" || k == "Enter" || k == "Space" || k == " " || k == "Down" || k == "Up" || k == "Left" || k == "Right" {
                            ms.open_select(ui, options, is_searchable, true);
                        } else if k == "Home" || k == "End" {
                            ms.open_select(ui, options, is_searchable, true);
                            ms.active_row = first_enabled_visible(visible, options, k == "End");
                            ms.reveal_active = true;
                        } else if k.len == 1 && !kev.ctrl && !kev.meta && !kev.alt && k[0] >= 33 && k[0] <= 126 {
                            ms.open_select(ui, options, is_searchable, true);
                            if !is_searchable {
                                ms.typeahead.resize(0);
                                ms.typeahead.push(ascii_lower(k[0]));
                                ms.type_clock.restart(false);
                                var ti: i64 = 0;
                                while ti < visible.len {
                                    let idx = visible[ti];
                                    if !options[idx].disabled
                                        && (starts_with_ci(options[idx].label, ms.typeahead)
                                            || keyword_starts_with_ci(options[idx].keywords, ms.typeahead))
                                    {
                                        ms.active_row = idx;
                                        ms.reveal_active = true;
                                        break;
                                    }
                                    ti += 1;
                                }
                            }
                        }
                    }
                }
                ki += 1;
            }
        }
    }

    // Pointer hover (ONLY on actual MouseMove so keyboard nav is never overridden) & option clicks
    let moved_mouse = ui.has_mouse_move();
    if ms.open && !ms.disabled {
        var r2: i64 = 0;
        while r2 < visible.len {
            let idx = visible[r2];
            let oid = kui_ui::eid_index(list_id, idx);
            if !options[idx].disabled {
                if moved_mouse && ui.is_hovered(oid) {
                    ms.active_row = idx;
                }
                if ui.was_clicked(oid) {
                    ev = ms.choose_option(ui, options, idx, trig_id, anim_id, rm, ui.was_clicked_keyboard(oid));
                    break;
                }
            }
            r2 += 1;
        }
    }

    // Re-sync active_pos after interaction updates
    active_pos = -1;
    vr = 0;
    while vr < visible.len {
        if visible[vr] == ms.active_row { active_pos = vr; break; }
        vr += 1;
    }

    let offs, content_h = compute_offsets(visible, options);
    let caption: const u8[:] = if ms.selected >= 0 && ms.selected < options.len {
        options[ms.selected].label
    } else if ms.placeholder.len > 0 {
        ms.placeholder
    } else {
        kui::tr(ui, "Select", "选择一项")
    };
    let old_caption: const u8[:] = if ms.prev_selected >= 0 && ms.prev_selected < options.len {
        options[ms.prev_selected].label
    } else {
        caption
    };

    // Unicode-accurate closed width + viewport clamping (fixes Chinese 3x UTF-8 inflation!)
    let ab = ui.bounds_of(anchor_id);
    let avail_w = max(78.0, ui.viewport_w - ab.origin.x - 8.0);
    let raw_closed = kui_ui::clampf(kui::label_advance(caption, 14.0) + 52.0, 78.0, 320.0);
    let closed_w = min(raw_closed, avail_w);
    let target_w = min(if ms.open { max(ms.panel_width, closed_w) } else { closed_w }, avail_w);

    let room_h = max(44.0, ui.viewport_h - ab.origin.y - TRIGGER_HEIGHT - 8.0);
    let list_h = min(content_h + 12.0, min(MAX_LIST_HEIGHT, room_h));

    // Scroll active row into view when stepping via keyboard
    if ms.open && ms.reveal_active && active_pos >= 0 && active_pos < offs.len {
        let lst .= ui.state_of(list_id);
        let row_top = offs[active_pos];
        let vis_h = max(OPTION_HEIGHT, list_h - 12.0);
        if row_top < lst.scroll_y { lst.scroll_y = row_top; }
        else if row_top + OPTION_HEIGHT > lst.scroll_y + vis_h { lst.scroll_y = row_top + OPTION_HEIGHT - vis_h; }
        ms.reveal_active = false;
    }

    var progress: f32 = if ms.open { 1.0 } else { 0.0 };
    var cur_w: f32 = target_w;
    var hi_y: f32 = if active_pos >= 0 && active_pos < offs.len { offs[active_pos] } else { 0.0 };
    var swap_t: f32 = 1.0;
    var anim_active = false;
    {
        let rs .= ui.state_of(anim_id);
        if !rs.initialized {
            rs.initialized = true;
            rs.primary_slide = kui_ui::slide_snappy(progress);
            rs.secondary_slide = kui_ui::slide_snappy(target_w);
        }
        rs.primary_slide.duration(if ms.open { 1.0 } else { 0.0 }, if ms.open { 0.40 } else { 0.34 }, rm);
        rs.secondary_slide.duration(target_w, 0.42, rm);
        let p_raw, pa = rs.primary_slide.value(rm);
        let w_raw, wa = rs.secondary_slide.value(rm);
        let age, ca = rs.clock.time(0.28, rm);
        progress = kui_ui::clamp01(p_raw);
        cur_w = min(w_raw, avail_w);
        swap_t = if ca { kui_ui::ease(age / 0.28) } else { 1.0 };
        if pa || wa || ca { anim_active = true; }
    }
    {
        let hs .= ui.state_of(hi_id);
        let target_hi: f32 = if active_pos >= 0 && active_pos < offs.len { offs[active_pos] } else { 0.0 };
        if !hs.initialized || ms.just_opened {
            hs.initialized = true;
            hs.primary_slide.reset(target_hi);
            ms.just_opened = false;
        }
        hs.primary_slide.duration(target_hi, 0.28, rm);
        let h_raw, ha = hs.primary_slide.value(rm);
        hi_y = h_raw;
        if ha { anim_active = true; }
    }
    if anim_active && !rm { ui.request_animation_frame(); }

    let box_h = TRIGGER_HEIGHT + progress * (list_h + 2.0);

    var label_slot = kui_ui::div(ui)
        .relative().flex_1().min_w(0.0).h(20.0).overflow_hidden()
        .flex_row().items_center()
        .child(
            kui_ui::div(ui).relative().top((1.0 - swap_t) * 6.0 * ms.swap_dir).opacity(swap_t)
                .child(kui_ui::text_el(ui, caption).text_size(14.0).font_medium().text_color(if ms.selected >= 0 { p.ink } else { p.faint }).whitespace_nowrap())
        );
    if swap_t < 0.99 {
        label_slot = label_slot.child(
            kui_ui::div(ui).absolute().left(0.0).top(-6.0 * swap_t * ms.swap_dir).opacity(1.0 - swap_t)
                .child(kui_ui::text_el(ui, old_caption).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
        );
    }

    var header_left = label_slot;
    if ms.open && is_searchable {
        header_left = kui_ui::div(ui)
            .flex_1().min_w(0.0).h_full().overflow_hidden()
            .flex_row().items_center().gap(8.0)
            .child(kui::glyph_icon(ui, kui::Glyph.Search, 14.0, p.faint))
            .child(kui::input_line(ui, ms.editor, ms.editor.placeholder, 14.0, 22.0, p.ink, p.faint, p.bright.opacity(0.18)));
    }

    let caret = kui_ui::div(ui)
        .id_u64(caret_id)
        .size(16.0).flex_none()
        .flex_row().items_center().justify_center().cursor_pointer()
        .child(kui::glyph_icon(ui, if ms.open { kui::Glyph.Up } else { kui::Glyph.Down }, 14.0, p.faint));

    var header = kui_ui::div(ui)
        .id_u64(trig_id)
        .role(kgpui::Role.ComboBox)
        .aria_label(ms.label)
        .expanded(ms.open)
        .disabled(ms.disabled)
        .tab_index(if ms.disabled { -1 } else { 0 })
        .w_full().h(TRIGGER_HEIGHT).pl(14.0).pr(12.0).flex_none()
        .flex_row().items_center().justify_between().gap(8.0)
        .focus_ring(p.focus)
        .child(header_left)
        .child(caret);
    if ms.disabled { header = header.cursor_not_allowed(); }
    else { header = header.cursor_pointer(); }

    var surface = kui_ui::div(ui)
        .id_u64(base)
        .w(cur_w).h(box_h)
        .rounded(r).bg(p.panel)
        .border_1().border_color(if ms.open { p.faint } else { p.line })
        .overflow_hidden()
        .flex_col()
        .child(header);
    if ms.open { surface = surface.shadow_md(); }
    if ms.disabled { surface = surface.opacity(0.5); }

    if progress > 0.01 {
        var content = kui_ui::div(ui)
            .relative().w_full()
            .flex_col().gap(OPTION_GAP);

        if active_pos >= 0 && visible.len > 0 {
            content = content.child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_child(base, "morph-highlight"))
                    .absolute().left(0.0).right(0.0).top(hi_y).h(OPTION_HEIGHT)
                    .rounded(r).bg(p.ink.opacity(0.065))
            );
        }

        if visible.len == 0 {
            content = content.child(
                kui_ui::div(ui).pt(12.0).px_pad(10.0).pb(14.0).flex_row().items_center()
                    .child(kui_ui::text_el(ui, kui::tr(ui, "No matches", "没有匹配项")).text_size(14.0).text_color(p.faint))
            );
        }

        var prev_idx: i64 = -1;
        var row: i64 = 0;
        while row < visible.len {
            let idx = visible[row];
            let opt = options[idx];
            let grp_changed = prev_idx < 0 || options[prev_idx].group != opt.group;
            if opt.group.len > 0 && grp_changed {
                var grp_hdr = kui_ui::div(ui)
                    .h(GROUP_LABEL_HEIGHT).pt(8.0).pb(4.0).px_pad(10.0)
                    .flex_row().items_center()
                    .child(kui_ui::text_el(ui, opt.group).text_size(12.0).text_color(p.faint).whitespace_nowrap());
                if prev_idx >= 0 { grp_hdr = grp_hdr.mt(4.0); }
                content = content.child(grp_hdr);
            }
            prev_idx = idx;

            let is_sel = ms.selected == idx;
            let is_act = ms.active_row == idx;
            let oid = kui_ui::eid_index(list_id, idx);

            var trailing = kui_ui::div(ui).flex_none().flex_row().items_center().gap(6.0);
            if opt.detail.len > 0 {
                trailing = trailing.child(
                    kui_ui::text_el(ui, opt.detail).text_size(12.0).text_color(p.faint).whitespace_nowrap()
                );
            }
            if is_sel {
                trailing = trailing.child(kui::glyph_icon(ui, kui::Glyph.Check, 16.0, p.ink));
            }

            var row_el = kui_ui::div(ui)
                .id_u64(oid)
                .role(kgpui::Role.ListBoxOption)
                .aria_label(opt.label)
                .selected(is_sel)
                .aria_active_descendant(is_act)
                .tab_index(-1)
                .disabled(opt.disabled)
                .w_full().h(OPTION_HEIGHT).pl(8.0).pr(10.0)
                .flex_row().items_center().justify_between().gap(8.0)
                .child(
                    kui_ui::text_el(ui, opt.label)
                        .text_size(14.0).font_medium()
                        .text_color(if is_act || is_sel { p.ink } else { p.secondary })
                        .flex_1().min_w(0.0).truncate()
                )
                .child(trailing);
            if opt.disabled {
                row_el = row_el.opacity(0.6).aria_description(kui::tr(ui, "Disabled", "不可用"));
            } else {
                row_el = row_el.cursor_pointer();
            }
            content = content.child(row_el);
            row += 1;
        }

        let list = kui_ui::div(ui)
            .id_u64(list_id)
            .role(kgpui::Role.ListBox)
            .aria_label(ms.label)
            .w_full().h(list_h).p(6.0)
            .overflow_y_scroll()
            .child(content);

        surface = surface.child(
            kui_ui::div(ui).w_full().opacity(progress)
                .flex_col()
                .child(kui_ui::div(ui).ml(12.0).mr(12.0).h(1.0).bg(p.line))
                .child(list)
        );
    }

    var anchor = kui_ui::div(ui)
        .id_u64(anchor_id)
        .relative()
        .w(closed_w).max_w(avail_w).h(TRIGGER_HEIGHT);

    if ms.open || progress > 0.01 {
        anchor = anchor.child(
            kui_ui::div(ui).overlay().absolute().left(0.0).top(0.0).child(surface)
        );
    } else {
        anchor = anchor.child(surface);
    }

    return anchor, ev;
}

var g_ms_status: MorphSelect = MorphSelect { id_str: "ms-status", label: "Status", placeholder: "Select", editor: kui::Editor { id: 0, .. }, .. };
var g_ms_assignee: MorphSelect = MorphSelect { id_str: "ms-assignee", label: "Assignee", placeholder: "Select", editor: kui::Editor { id: 0, .. }, .. };
var g_ms_priority: MorphSelect = MorphSelect { id_str: "ms-priority", label: "Priority", placeholder: "Select", editor: kui::Editor { id: 0, .. }, .. };

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();

    let g_open = kui::tr(ui, "Open", "开放");
    let g_closed = kui::tr(ui, "Closed", "已关闭");
    let status_opts: MorphOption[6] = [
        MorphOption { value: "backlog", label: kui::tr(ui, "Backlog", "待处理"), group: g_open, keywords: "later queue" },
        MorphOption { value: "todo", label: kui::tr(ui, "To do", "待办"), group: g_open, keywords: "next ready" },
        MorphOption { value: "progress", label: kui::tr(ui, "In progress", "进行中"), group: g_open, keywords: "active wip" },
        MorphOption { value: "review", label: kui::tr(ui, "In review", "审核中"), group: g_open, keywords: "pr qa" },
        MorphOption { value: "done", label: kui::tr(ui, "Done", "已完成"), group: g_closed, keywords: "shipped complete" },
        MorphOption { value: "cancelled", label: kui::tr(ui, "Cancelled", "已取消"), group: g_closed, keywords: "dropped wontfix" },
    ];
    let assignee_opts: MorphOption[5] = [
        MorphOption { value: "jasmine", label: "Jasmine Brooks", detail: kui::tr(ui, "Design", "设计"), keywords: "ux ui" },
        MorphOption { value: "marcus", label: "Marcus Johnson", detail: kui::tr(ui, "Frontend", "前端"), keywords: "web css" },
        MorphOption { value: "emma", label: "Emma Collins", detail: kui::tr(ui, "Systems", "系统"), keywords: "rust core" },
        MorphOption { value: "daniel", label: "Daniel Kim", detail: kui::tr(ui, "Checkout", "结账"), keywords: "payments" },
        MorphOption { value: "none", label: kui::tr(ui, "Unassigned", "未指派"), keywords: "nobody" },
    ];
    let priority_opts: MorphOption[4] = [
        MorphOption { value: "urgent", label: kui::tr(ui, "Urgent", "紧急"), keywords: "p0" },
        MorphOption { value: "high", label: kui::tr(ui, "High", "高"), keywords: "p1" },
        MorphOption { value: "medium", label: kui::tr(ui, "Medium", "中"), keywords: "p2" },
        MorphOption { value: "low", label: kui::tr(ui, "Low", "低"), keywords: "p3" },
    ];

    let search_ph = kui::tr(ui, "Search options", "搜索选项");
    if ui.begin_demo("demo:morph-select", false) {
        g_ms_status = new("ms-status", "Status", true, 240.0, search_ph).with_value(status_opts, "progress");
        g_ms_assignee = new("ms-assignee", "Assignee", false, 240.0, search_ph).with_value(assignee_opts, "jasmine");
        g_ms_priority = new("ms-priority", "Priority", false, 220.0, search_ph).with_value(priority_opts, "high");
    }
    g_ms_status.label = kui::tr(ui, "Status", "状态");
    g_ms_status.editor.placeholder = search_ph;
    g_ms_assignee.label = kui::tr(ui, "Assignee", "负责人");
    g_ms_priority.label = kui::tr(ui, "Priority", "优先级");

    let was_open_0 = g_ms_status.open;
    let was_open_1 = g_ms_assignee.open;
    let was_open_2 = g_ms_priority.open;

    let el_status, _ = g_ms_status.render(ui, status_opts);
    let el_assignee, _ = g_ms_assignee.render(ui, assignee_opts);
    let el_priority, _ = g_ms_priority.render(ui, priority_opts);

    if !was_open_0 && g_ms_status.open { g_ms_assignee.open = false; g_ms_priority.open = false; }
    else if !was_open_1 && g_ms_assignee.open { g_ms_status.open = false; g_ms_priority.open = false; }
    else if !was_open_2 && g_ms_priority.open { g_ms_status.open = false; g_ms_assignee.open = false; }

    let lbl_w: f32 = if ui.viewport_w < 380.0 { 76.0 } else { 104.0 };
    let row0 = kui_ui::div(ui).w_full().py_pad(10.0)
        .flex_row().items_center().gap(12.0)
        .child(kui_ui::div(ui).w(lbl_w).flex_none().child(kui_ui::text_el(ui, kui::tr(ui, "Status", "状态")).text_size(13.0).text_color(p.secondary).whitespace_nowrap()))
        .child(kui_ui::div(ui).flex_1().min_w(0.0).child(el_status));

    let row1 = kui_ui::div(ui).w_full().py_pad(10.0).border_t_1().border_color(p.line)
        .flex_row().items_center().gap(12.0)
        .child(kui_ui::div(ui).w(lbl_w).flex_none().child(kui_ui::text_el(ui, kui::tr(ui, "Assignee", "负责人")).text_size(13.0).text_color(p.secondary).whitespace_nowrap()))
        .child(kui_ui::div(ui).flex_1().min_w(0.0).child(el_assignee));

    let row2 = kui_ui::div(ui).w_full().py_pad(10.0).border_t_1().border_color(p.line)
        .flex_row().items_center().gap(12.0)
        .child(kui_ui::div(ui).w(lbl_w).flex_none().child(kui_ui::text_el(ui, kui::tr(ui, "Priority", "优先级")).text_size(13.0).text_color(p.secondary).whitespace_nowrap()))
        .child(kui_ui::div(ui).flex_1().min_w(0.0).child(el_priority));

    let w_cap = min(500.0, max(280.0, ui.viewport_w - 32.0));
    kui_ui::div(ui)
        .w(w_cap).max_w(500.0).pb(56.0)
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full().p(20.0)
                .rounded(r).bg(p.panel).border_1().border_color(p.line)
                .flex_col().gap(4.0)
                .child(
                    kui_ui::div(ui).w_full().pb(14.0).mb(4.0).border_b_1().border_color(p.line)
                        .flex_col().gap(5.0)
                        .child(kui_ui::text_el(ui, "KUI-418").text_size(11.5).text_color(p.faint))
                        .child(
                            kui_ui::text_el(ui, kui::tr(ui, "Checkout button stalls on Safari 17", "Safari 17 上结账按钮偶发卡顿"))
                                .text_size(16.0).font_semibold().text_color(p.ink)
                        )
                        .child(
                            kui_ui::text_el(
                                ui,
                                kui::tr(
                                    ui,
                                    "Apple Pay sheet closes without resolving the payment promise when shipping address changes.",
                                    "修改收货地址后关闭 Apple Pay 面板时，支付状态未能及时恢复。"
                                )
                            ).text_size(13.0).line_height(19.0).text_color(p.secondary)
                        )
                )
                .child(row0)
                .child(row1)
                .child(row2)
        )
}
