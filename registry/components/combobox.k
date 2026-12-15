// Combobox — Editable, filterable single-choice picker delegating directly to KUI's Picker primitive.
// Exact 1:1 pure-K port of KUI registry/src/components/combobox.rs,
// primitives/picker.rs, primitives/flyout.rs, and apps/story/src/family_story/workspace.rs.

namespace kui_combobox;

import std;
import engine.color;
import engine.style;
import engine.state;
import engine.element;
import primitives.control;
import primitives.picker;

struct ComboboxStyle {}

struct SelectionChanged {
    value: const u8[:] = "",
    index: i64 = -1,
    has_value: bool = false,
    changed: bool = false,
}

struct Combobox {
    picker: kui::Picker,
}

fn trigger_id(id: const u8[:]) -> u64 { kui::picker_trigger_id(id) }
fn label_id(id: const u8[:]) -> u64 { kui::picker_label_id(id) }
fn editor_id(id: const u8[:]) -> u64 { kui::picker_editor_id(id) }
fn clear_id(id: const u8[:]) -> u64 { kui::picker_clear_id(id) }
fn popup_id(id: const u8[:]) -> u64 { kui::picker_popup_id(id) }
fn list_id(id: const u8[:]) -> u64 { kui::picker_list_id(id) }
fn option_id(id: const u8[:], idx: i64) -> u64 { kui::picker_option_id(id, idx) }

fn new(
    id: const u8[:] = "owner",
    label: const u8[:] = "Owner",
    placeholder: const u8[:] = "",
) -> Combobox {
    var pk = kui::picker_new(id, label, true);
    if placeholder.len > 0 {
        pk = pk.with_placeholder(placeholder);
    }
    Combobox { picker: pk }
}

fn with_placeholder(cb: Combobox, placeholder: const u8[:]) -> Combobox {
    Combobox { picker: cb.picker.with_placeholder(placeholder) }
}

fn with_description(cb: Combobox, desc: const u8[:]) -> Combobox {
    Combobox { picker: cb.picker.with_description(desc) }
}

fn with_disabled(cb: Combobox, disabled: bool) -> Combobox {
    Combobox { picker: cb.picker.with_disabled(disabled) }
}

fn with_value(cb: Combobox, options: const kui::PickerOption[:], key: const u8[:]) -> Combobox {
    Combobox { picker: cb.picker.with_value(options, key) }
}

fn is_open(cb: const Combobox&) -> bool {
    cb.picker.is_open()
}

fn value(cb: const Combobox&, options: const kui::PickerOption[:]) -> const u8[:], bool {
    cb.picker.value(options)
}

fn set_value(
    cb: Combobox&,
    options: const kui::PickerOption[:],
    key: const u8[:],
    has_key: bool = true,
    rm: bool = false,
) {
    cb.picker.set_value(options, key, has_key, rm);
}

fn render(
    cb: Combobox&,
    ui: kui_ui::Ui&,
    options: const kui::PickerOption[:],
) -> kui_ui::El, SelectionChanged {
    let el, pev = kui::picker_render(cb.picker, ui, options);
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
    cb: Combobox = Combobox {
        picker: kui::Picker {
            id_str: "owner",
            label: "Owner",
            searchable: true,
            ..
        },
    },
}

var demo_slots: DemoSlot[24] = [DemoSlot {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:combobox");
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 24 { ui.preview_slot } else { 0 };
    let slot .= demo_slots[slot_idx];

    let options: kui::PickerOption[3] = [
        kui::picker_option("emma", kui::tr(ui, "Emma Collins", "艾玛·柯林斯")).with_keywords("emma design 艾玛"),
        kui::picker_option("marcus", kui::tr(ui, "Marcus Johnson", "马库斯·约翰逊")).with_keywords("marcus engineering 马库斯"),
        kui::picker_option("ava", kui::tr(ui, "Ava Mitchell", "艾娃·米切尔")).with_keywords("ava product 艾娃"),
    ];

    let lbl = kui::tr(ui, "Owner", "负责人");
    var need_init = false;
    {
        let rs .= ui.state_of(sid);
        if !rs.initialized {
            rs.initialized = true;
            need_init = true;
        }
    }

    if need_init {
        slot.cb = new("owner", lbl, "").with_value(options, "emma");
    }
    slot.cb.picker.label = lbl;

    let el, _ = slot.cb.render(ui, options);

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
