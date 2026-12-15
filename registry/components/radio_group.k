// RadioGroup — Selectable options using stable host keys with descriptions.
// Delegates directly to `kui::form_choices_render` (`primitives/form_choices.k`).
// Exact 1:1 port of KUI registry/src/components/radio_group.rs & family_story/forms.rs.

namespace kui_radio_group;

import std;
import engine.motion;
import engine.state;
import engine.element;
import primitives.control;
import primitives.form_choices;

struct FormOption {
    key: const u8[:],
    label: const u8[:],
    detail: const u8[:] = "",
    disabled: bool = false,
}

struct SelectionChanged {
    key: const u8[:],
    index: i64,
    changed: bool = false,
}

struct RadioGroupLayout {}

struct RadioGroup {
    id_str: const u8[:],
    title: const u8[:] = "",
    selected: i64 = -1,
    pending_select: i64 = -1,
    choices: kui::FormChoices = kui::FormChoices { id_str: "", label: "", .. },
}

fn new(id: const u8[:], label: const u8[:] = "") -> RadioGroup {
    RadioGroup {
        id_str: id,
        title: label,
        selected: -1,
        pending_select: -1,
        choices: kui::form_choices_new(id, label, kui::ChoiceArrangement.RadioList),
    }
}

fn new_with_index(id: const u8[:], selected: i64) -> RadioGroup {
    RadioGroup {
        id_str: id,
        title: "",
        selected: selected,
        pending_select: selected,
        choices: kui::form_choices_new(id, "", kui::ChoiceArrangement.RadioList),
    }
}

fn with_title(rg: RadioGroup&, title: const u8[:]) -> RadioGroup& {
    rg.title = title;
    rg.choices.label = title;
    return rg;
}

fn with_description(rg: RadioGroup&, description: const u8[:]) -> RadioGroup& {
    rg.choices.description = description;
    return rg;
}

fn set_selected(rg: RadioGroup&, options: const kui::FormOption[:], keys: const (const u8[:])[:]) {
    kui::set_selected_keys(rg.choices, options, keys);
    rg.pending_select = -1;
    let idxs = kui::selected_indices(rg.choices);
    rg.selected = if idxs.len > 0 { idxs[0] } else { -1 };
}

fn with_selected(rg: RadioGroup&, options: const kui::FormOption[:], keys: const (const u8[:])[:]) -> RadioGroup& {
    rg.set_selected(options, keys);
    return rg;
}

fn selected(rg: const RadioGroup&) -> i64[>..] {
    kui::selected_indices(rg.choices)
}

fn selected_key(rg: const RadioGroup&, options: const kui::FormOption[:]) -> const u8[:] {
    let idxs = kui::selected_indices(rg.choices);
    if idxs.len > 0 && idxs[0] >= 0 && idxs[0] < options.len {
        return options[idxs[0]].value;
    }
    ""
}

fn clear(rg: RadioGroup&) -> bool {
    rg.pending_select = -1;
    rg.selected = -1;
    kui::clear(rg.choices)
}

fn sync_pending_selection(rg: RadioGroup&, options: const kui::FormOption[:]) {
    if rg.choices.id_str.len == 0 {
        rg.choices = kui::form_choices_new(rg.id_str, rg.title, kui::ChoiceArrangement.RadioList);
    }
    rg.choices.arrangement = kui::ChoiceArrangement.RadioList;
    rg.choices.label = rg.title;
    if rg.pending_select >= 0 && rg.pending_select < options.len && rg.choices.slots.len == 0 {
        let key_arr: (const u8[:])[1] = [options[rg.pending_select].value];
        kui::set_selected_keys(rg.choices, options, key_arr);
        rg.pending_select = -1;
    }
}

fn render_options(rg: RadioGroup&, ui: kui_ui::Ui&, options: const kui::FormOption[:]) -> kui_ui::El, SelectionChanged {
    sync_pending_selection(rg, options);
    let el, changed = kui::form_choices_render(rg.choices, ui, options);
    let idxs = kui::selected_indices(rg.choices);
    rg.selected = if idxs.len > 0 { idxs[0] } else { -1 };
    let key: const u8[:] = if rg.selected >= 0 && rg.selected < options.len { options[rg.selected].value } else { "" };
    return kui_ui::El { idx: el.idx, ui: ui }, SelectionChanged { key: key, index: rg.selected, changed: changed };
}

fn render_items(rg: RadioGroup&, ui: kui_ui::Ui&, items: const FormOption[:]) -> kui_ui::El, SelectionChanged {
    var options: kui::FormOption[>..] = [];
    options.resize(items.len, kui::FormOption { value: "", label: "" });
    var i: i64 = 0;
    while i < items.len {
        options[i] = kui::FormOption {
            value: items[i].key,
            label: items[i].label,
            description: items[i].detail,
            disabled: items[i].disabled,
        };
        i += 1;
    }
    render_options(rg, ui, options)
}

// Backwards-compatible parallel-slice render signature.
fn render(rg: RadioGroup&, ui: kui_ui::Ui&, labels: const (const u8[:])[:], descs: const (const u8[:])[:]) -> kui_ui::El, bool {
    var options: kui::FormOption[>..] = [];
    options.resize(labels.len, kui::FormOption { value: "", label: "" });
    var i: i64 = 0;
    while i < labels.len {
        let detail: const u8[:] = if i < descs.len { descs[i] } else { "" };
        options[i] = kui::FormOption { value: labels[i], label: labels[i], description: detail };
        i += 1;
    }
    let el, ev = render_options(rg, ui, options);
    return el, ev.changed;
}

struct RadioDemoSlot {
    selected: i64 = 0,
    active: i64 = 0,
    offset: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    has_offset: bool = false,
    marks: kui_ui::Slide[3] = [
        kui_ui::Slide { omega: 20.14 },
        kui_ui::Slide { omega: 20.14 },
        kui_ui::Slide { omega: 20.14 },
    ],
}

var rg_demo_slots: RadioDemoSlot[24] = [RadioDemoSlot {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot_idx = max(0, min(23, ui.preview_slot));
    let st .= rg_demo_slots[slot_idx];

    let options: kui::FormOption[3] = [
        kui::FormOption {
            value: "focused",
            label: kui::tr(ui, "Focused review", "专注评审"),
            description: kui::tr(ui, "One reviewer at a time.", "一次由一人评审。"),
        },
        kui::FormOption {
            value: "open",
            label: kui::tr(ui, "Open review", "开放评审"),
            description: kui::tr(ui, "Everyone can comment together.", "所有人都能一起评论。"),
        },
        kui::FormOption {
            value: "async",
            label: kui::tr(ui, "Async review", "异步评审"),
            description: kui::tr(ui, "Reviewers leave notes when they can.", "成员可在方便时留下意见。"),
        },
    ];

    if ui.begin_demo("demo:radio-group:session") {
        st.selected = 0;
        st.active = 0;
        st.offset = kui_ui::slide_snappy(0.0);
        st.has_offset = true;
        st.marks[0] = kui_ui::slide_snappy(1.0);
        st.marks[1] = kui_ui::slide_snappy(0.0);
        st.marks[2] = kui_ui::slide_snappy(0.0);
    }

    var rg = new("radio-group", kui::tr(ui, "Review mode", "评审模式"));
    kui::form_choices_sync(rg.choices, options);
    var i: i64 = 0;
    while i < 3 {
        rg.choices.slots[i].selected = i == st.selected;
        rg.choices.slots[i].mark = st.marks[i];
        i += 1;
    }
    rg.choices.active = st.active;
    rg.choices.offset = st.offset;
    rg.choices.has_offset = st.has_offset;

    let el, _ = render_options(rg, ui, options);

    st.selected = rg.selected;
    st.active = rg.choices.active;
    st.offset = rg.choices.offset;
    st.has_offset = rg.choices.has_offset;
    i = 0;
    while i < 3 && i < rg.choices.slots.len {
        st.marks[i] = rg.choices.slots[i].mark;
        i += 1;
    }
    el
}
