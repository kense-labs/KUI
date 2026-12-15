// Select — Single-choice picker delegating directly to KUI's Picker primitive (searchable = false).
// Exact 1:1 pure-K port of KUI registry/src/components/select.rs,
// primitives/picker.rs, primitives/flyout.rs, and apps/story/src/family_story/workspace.rs.

namespace kui_select;

import std;
import engine.color;
import engine.style;
import engine.state;
import engine.element;
import primitives.control;
import primitives.picker;

struct SelectStyle {}

struct SelectionChanged {
    value: const u8[:] = "",
    index: i64 = -1,
    has_value: bool = false,
    changed: bool = false,
}

struct Select {
    picker: kui::Picker,
}

fn trigger_id(id: const u8[:]) -> u64 { kui::picker_trigger_id(id) }
fn label_id(id: const u8[:]) -> u64 { kui::picker_label_id(id) }
fn popup_id(id: const u8[:]) -> u64 { kui::picker_popup_id(id) }
fn list_id(id: const u8[:]) -> u64 { kui::picker_list_id(id) }
fn option_id(id: const u8[:], idx: i64) -> u64 { kui::picker_option_id(id, idx) }

fn new(
    id: const u8[:] = "team",
    label: const u8[:] = "Team",
    placeholder: const u8[:] = "",
) -> Select {
    var pk = kui::picker_new(id, label, false);
    if placeholder.len > 0 {
        pk = pk.with_placeholder(placeholder);
    }
    Select { picker: pk }
}

fn with_placeholder(s: Select, placeholder: const u8[:]) -> Select {
    Select { picker: s.picker.with_placeholder(placeholder) }
}

fn with_description(s: Select, desc: const u8[:]) -> Select {
    Select { picker: s.picker.with_description(desc) }
}

fn with_disabled(s: Select, disabled: bool) -> Select {
    Select { picker: s.picker.with_disabled(disabled) }
}

fn with_value(s: Select, options: const kui::PickerOption[:], key: const u8[:]) -> Select {
    Select { picker: s.picker.with_value(options, key) }
}

fn is_open(s: const Select&) -> bool {
    s.picker.is_open()
}

fn value(s: const Select&, options: const kui::PickerOption[:]) -> const u8[:], bool {
    s.picker.value(options)
}

fn set_value(
    s: Select&,
    options: const kui::PickerOption[:],
    key: const u8[:],
    has_key: bool = true,
    rm: bool = false,
) {
    s.picker.set_value(options, key, has_key, rm);
}

fn render(
    s: Select&,
    ui: kui_ui::Ui&,
    options: const kui::PickerOption[:],
) -> kui_ui::El, SelectionChanged {
    let el, pev = kui::picker_render(s.picker, ui, options);
    let val_str: const u8[:] = if pev.has_value && pev.value_idx >= 0 && pev.value_idx < options.len {
        options[pev.value_idx].value
    } else {
        ""
    };
    return el, SelectionChanged {
        value: val_str,
        index: pev.value_idx,
        has_value: pev.has_value,
        changed: pev.changed,
    };
}

struct DemoSlot {
    sel: Select = Select {
        picker: kui::Picker {
            id_str: "team",
            label: "Team",
            searchable: false,
            ..
        },
    },
}

var demo_slots: DemoSlot[24] = [DemoSlot {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:select");
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 24 { ui.preview_slot } else { 0 };
    let slot .= demo_slots[slot_idx];

    let options: kui::PickerOption[3] = [
        kui::picker_option("design", kui::tr(ui, "Design", "设计")),
        kui::picker_option("engineering", kui::tr(ui, "Engineering", "工程")),
        kui::picker_option("research", kui::tr(ui, "Research", "研究")),
    ];

    let lbl = kui::tr(ui, "Team", "团队");
    let desc = kui::tr(ui, "Choose the team that owns this work.", "选择负责这项工作的团队。");
    var need_init = false;
    {
        let rs .= ui.state_of(sid);
        if !rs.initialized {
            rs.initialized = true;
            need_init = true;
        }
    }

    if need_init {
        slot.sel = new("team", lbl, "")
            .with_description(desc)
            .with_value(options, "design");
    }
    slot.sel.picker.label = lbl;
    slot.sel.picker.description = desc;

    let el, _ = slot.sel.render(ui, options);

    let w_cap = min(538.0, min(ui.viewport_w * 0.86, max(1.0, ui.viewport_w - 32.0)));
    kui_ui::div(ui)
        .w(w_cap)
        .max_w(538.0)
        .pb(32.0)
        .flex_col()
        .items_stretch()
        .justify_start()
        .child(el)
}
