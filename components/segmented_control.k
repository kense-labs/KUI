// SegmentedControl — Selectable options in a rectangular 8px segmented bar with sliding indicator.
// Delegates directly to `kui::form_choices_render` (`primitives/form_choices.k`).
// Exact 1:1 port of KUI registry/src/components/segmented_control.rs & family_story/forms.rs.

namespace kui_segmented_control;

import std;
import engine.motion;
import engine.state;
import engine.element;
import primitives.control;
import primitives.form_choices;

struct FormOption {
    key: const u8[:],
    label: const u8[:],
    disabled: bool = false,
}

struct SelectionChanged {
    key: const u8[:],
    index: i64,
    changed: bool = false,
}

struct SegmentedControlLayout {}

struct SegmentedControl {
    id_str: const u8[:],
    title: const u8[:] = "",
    selected: i64 = -1,
    pending_select: i64 = -1,
    choices: kui::FormChoices = kui::FormChoices { id_str: "", label: "", .. },
}

fn new(id: const u8[:], label: const u8[:] = "") -> SegmentedControl {
    SegmentedControl {
        id_str: id,
        title: label,
        selected: -1,
        pending_select: -1,
        choices: kui::form_choices_new(id, label, kui::ChoiceArrangement.Segmented),
    }
}

fn new_with_index(id: const u8[:], selected: i64) -> SegmentedControl {
    SegmentedControl {
        id_str: id,
        title: "",
        selected: selected,
        pending_select: selected,
        choices: kui::form_choices_new(id, "", kui::ChoiceArrangement.Segmented),
    }
}

fn with_title(sc: SegmentedControl&, title: const u8[:]) -> SegmentedControl& {
    sc.title = title;
    sc.choices.label = title;
    return sc;
}

fn with_description(sc: SegmentedControl&, description: const u8[:]) -> SegmentedControl& {
    sc.choices.description = description;
    return sc;
}

fn set_selected(sc: SegmentedControl&, options: const kui::FormOption[:], keys: const (const u8[:])[:]) {
    kui::set_selected_keys(sc.choices, options, keys);
    sc.pending_select = -1;
    let idxs = kui::selected_indices(sc.choices);
    sc.selected = if idxs.len > 0 { idxs[0] } else { -1 };
}

fn with_selected(sc: SegmentedControl&, options: const kui::FormOption[:], keys: const (const u8[:])[:]) -> SegmentedControl& {
    sc.set_selected(options, keys);
    return sc;
}

fn selected(sc: const SegmentedControl&) -> i64[>..] {
    kui::selected_indices(sc.choices)
}

fn selected_key(sc: const SegmentedControl&, options: const kui::FormOption[:]) -> const u8[:] {
    let idxs = kui::selected_indices(sc.choices);
    if idxs.len > 0 && idxs[0] >= 0 && idxs[0] < options.len {
        return options[idxs[0]].value;
    }
    ""
}

fn clear(sc: SegmentedControl&) -> bool {
    sc.pending_select = -1;
    sc.selected = -1;
    kui::clear(sc.choices)
}

fn sync_pending_selection(sc: SegmentedControl&, options: const kui::FormOption[:]) {
    if sc.choices.id_str.len == 0 {
        sc.choices = kui::form_choices_new(sc.id_str, sc.title, kui::ChoiceArrangement.Segmented);
    }
    sc.choices.arrangement = kui::ChoiceArrangement.Segmented;
    sc.choices.label = sc.title;
    if sc.pending_select >= 0 && sc.pending_select < options.len && sc.choices.slots.len == 0 {
        let key_arr: (const u8[:])[1] = [options[sc.pending_select].value];
        kui::set_selected_keys(sc.choices, options, key_arr);
        sc.pending_select = -1;
    }
}

fn render_options(sc: SegmentedControl&, ui: kui_ui::Ui&, options: const kui::FormOption[:]) -> kui_ui::El, SelectionChanged {
    sync_pending_selection(sc, options);
    let el, changed = kui::form_choices_render(sc.choices, ui, options);
    let idxs = kui::selected_indices(sc.choices);
    sc.selected = if idxs.len > 0 { idxs[0] } else { -1 };
    let key: const u8[:] = if sc.selected >= 0 && sc.selected < options.len { options[sc.selected].value } else { "" };
    return kui_ui::El { idx: el.idx, ui: ui }, SelectionChanged { key: key, index: sc.selected, changed: changed };
}

fn render_items(sc: SegmentedControl&, ui: kui_ui::Ui&, items: const FormOption[:]) -> kui_ui::El, SelectionChanged {
    var options: kui::FormOption[>..] = [];
    options.resize(items.len, kui::FormOption { value: "", label: "" });
    var i: i64 = 0;
    while i < items.len {
        options[i] = kui::FormOption {
            value: items[i].key,
            label: items[i].label,
            disabled: items[i].disabled,
        };
        i += 1;
    }
    render_options(sc, ui, options)
}

// Backwards-compatible string-slice render signature.
fn render(sc: SegmentedControl&, ui: kui_ui::Ui&, items: const (const u8[:])[:]) -> kui_ui::El, bool {
    var options: kui::FormOption[>..] = [];
    options.resize(items.len, kui::FormOption { value: "", label: "" });
    var i: i64 = 0;
    while i < items.len {
        options[i] = kui::FormOption { value: items[i], label: items[i] };
        i += 1;
    }
    let el, ev = render_options(sc, ui, options);
    return el, ev.changed;
}

struct SegDemoSlot {
    selected: i64 = 0,
    active: i64 = 0,
    offset: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    has_offset: bool = false,
}

var sc_demo_slots: SegDemoSlot[24] = [SegDemoSlot {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot_idx = max(0, min(23, ui.preview_slot));
    let st .= sc_demo_slots[slot_idx];

    let options: kui::FormOption[3] = [
        kui::FormOption { value: "review", label: kui::tr(ui, "Review", "评审") },
        kui::FormOption { value: "activity", label: kui::tr(ui, "Activity", "动态") },
        kui::FormOption { value: "files", label: kui::tr(ui, "Files", "文件") },
    ];

    if ui.begin_demo("demo:segmented-control:session") {
        st.selected = 0;
        st.active = 0;
        st.offset = kui_ui::slide_snappy(0.0);
        st.has_offset = true;
    }

    var sc = new("segmented-control", kui::tr(ui, "Project view", "项目视图"));
    kui::form_choices_sync(sc.choices, options);
    var i: i64 = 0;
    while i < 3 {
        sc.choices.slots[i].selected = i == st.selected;
        i += 1;
    }
    sc.choices.active = st.active;
    sc.choices.offset = st.offset;
    sc.choices.has_offset = st.has_offset;

    let el, _ = render_options(sc, ui, options);

    st.selected = sc.selected;
    st.active = sc.choices.active;
    st.offset = sc.choices.offset;
    st.has_offset = sc.choices.has_offset;
    el
}
