// MultiSelect — Multi-choice picker delegating directly to KUI's FormChoices (MultiList) primitive.
// Exact 1:1 pure-K port of KUI registry/src/components/multi_select.rs,
// primitives/form_choices.rs, primitives/form_chrome.rs, and apps/story/src/family_story/forms.rs.

namespace kui_multi_select;

import std;
import engine.color;
import engine.style;
import engine.state;
import engine.element;
import primitives.control;
import primitives.form_choices;

enum Arrangement {
    Radio,
    Segments,
    Chips,
    Multi,
}

struct MultiSelectLayout {}

struct SelectionChanged {
    mask: u64 = 0,
    changed: bool = false,
    indices: i64[>..] = [],
}

struct MultiSelect {
    choices: kui::FormChoices,
}

fn base_id(id: const u8[:]) -> u64 { kui::form_choices_base_id(id) }
fn trigger_id(id: const u8[:]) -> u64 { kui::form_choices_trigger_id(id) }
fn anchor_id(id: const u8[:]) -> u64 { kui::form_choices_anchor_id(id) }
fn clear_id(id: const u8[:]) -> u64 { kui::form_choices_clear_id(id) }
fn chevron_id(id: const u8[:]) -> u64 { kui::form_choices_chevron_id(id) }
fn search_id(id: const u8[:]) -> u64 { kui::form_choices_search_id(id) }
fn option_id(id: const u8[:], idx: i64) -> u64 { kui::form_choices_option_id(id, idx) }
fn chip_id(id: const u8[:], idx: i64) -> u64 { kui::form_choices_chip_id(id, idx) }

fn new(
    id: const u8[:] = "focus-areas",
    label: const u8[:] = "Focus areas",
    search_ph: const u8[:] = "",
) -> MultiSelect {
    var fc = kui::form_choices_new(id, label, kui::ChoiceArrangement.MultiList);
    if search_ph.len > 0 {
        fc.search.placeholder = search_ph;
    }
    MultiSelect { choices: fc }
}

fn with_description(ms: MultiSelect&, desc: const u8[:]) -> MultiSelect& {
    ms.choices.description = desc;
    return ms;
}

fn with_selected(
    ms: MultiSelect&,
    items: const kui::FormOption[:],
    keys: const (const u8[:])[:],
) -> MultiSelect& {
    ms.choices.set_selected_keys(items, keys);
    return ms;
}

fn set_selected(
    ms: MultiSelect&,
    items: const kui::FormOption[:],
    keys: const (const u8[:])[:],
) {
    ms.choices.set_selected_keys(items, keys);
}

fn selected_indices(ms: const MultiSelect&) -> i64[>..] {
    ms.choices.selected_indices()
}

fn selected_count(ms: const MultiSelect&) -> i64 {
    kui::form_choices_selected_count(ms.choices)
}

fn is_selected(ms: const MultiSelect&, items: const kui::FormOption[:], key: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < items.len && i < ms.choices.slots.len {
        if items[i].value == key {
            return ms.choices.slots[i].selected;
        }
        i += 1;
    }
    false
}

fn is_open(ms: const MultiSelect&) -> bool {
    ms.choices.open
}

fn clear(ms: MultiSelect&) -> bool {
    ms.choices.clear()
}

fn render(
    ms: MultiSelect&,
    ui: kui_ui::Ui&,
    items: const kui::FormOption[:],
) -> kui_ui::El, SelectionChanged {
    let el, changed = kui::form_choices_render(ms.choices, ui, items);
    let idxs = ms.choices.selected_indices();
    var mask: u64 = 0;
    var k: i64 = 0;
    while k < idxs.len {
        if idxs[k] >= 0 && idxs[k] < 63 {
            mask |= (1 as u64) << (idxs[k] as u64);
        }
        k += 1;
    }
    return el, SelectionChanged {
        indices: idxs,
        mask: mask,
        changed: changed,
    };
}

var demo_ms_0: MultiSelect = MultiSelect { choices: kui::FormChoices { id_str: "focus-areas", label: "Focus areas", arrangement: kui::ChoiceArrangement.MultiList, .. } };
var demo_ms_1: MultiSelect = MultiSelect { choices: kui::FormChoices { id_str: "focus-areas", label: "Focus areas", arrangement: kui::ChoiceArrangement.MultiList, .. } };
var demo_ms_2: MultiSelect = MultiSelect { choices: kui::FormChoices { id_str: "focus-areas", label: "Focus areas", arrangement: kui::ChoiceArrangement.MultiList, .. } };
var demo_ms_3: MultiSelect = MultiSelect { choices: kui::FormChoices { id_str: "focus-areas", label: "Focus areas", arrangement: kui::ChoiceArrangement.MultiList, .. } };

fn demo_render_slot(ms: MultiSelect&, ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:multi-select");

    let items: kui::FormOption[5] = [
        kui::form_option("type", kui::tr(ui, "Typography", "排版")),
        kui::form_option("motion", kui::tr(ui, "Motion", "动效")),
        kui::form_option("layout", kui::tr(ui, "Layout", "布局")),
        kui::form_option("color", kui::tr(ui, "Color", "色彩")),
        kui::form_option("accessibility", kui::tr(ui, "Accessibility", "无障碍")),
    ];

    let lbl = kui::tr(ui, "Focus areas", "评审重点");
    let desc = kui::tr(ui, "Pick the areas to include in the review.", "选择要纳入评审的领域。");
    var need_init = false;
    {
        let rs .= ui.state_of(sid);
        if !rs.initialized {
            rs.initialized = true;
            need_init = true;
        }
    }

    if need_init {
        let initial_keys: (const u8[:])[1] = ["motion"];
        ms.choices.open = false;
        ms.choices.active = 0;
        ms.choices.search.set_text("");
        ms.choices.popup.visible = false;
        ms.choices.popup.spring.reset(0.0);
        ms.choices.popup.alpha = 0.0;
        ms.choices.popup.alpha_start = 0.0;
        ms.choices.description = desc;
        ms.set_selected(items, initial_keys);
    }
    ms.choices.label = lbl;
    ms.choices.description = desc;

    let el, _ = ms.render(ui, items);
    let w_cap = min(538.0, max(1.0, ui.viewport_w - 16.0));
    ui.nodes[el.idx].style.width = kui_ui::SizeSpec.Px { val: w_cap };
    ui.nodes[el.idx].style.max_width = w_cap;

    kui_ui::div(ui)
        .w(w_cap)
        .max_w(538.0)
        .min_h(130.0)
        .flex_col()
        .justify_start()
        .child(el)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let k = (if ui.preview_slot >= 0 { ui.preview_slot } else { 0 }) & 3;
    if k == 1 { return demo_render_slot(demo_ms_1, ui); }
    if k == 2 { return demo_render_slot(demo_ms_2, ui); }
    if k == 3 { return demo_render_slot(demo_ms_3, ui); }
    demo_render_slot(demo_ms_0, ui)
}
