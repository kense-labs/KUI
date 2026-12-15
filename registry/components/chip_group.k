// ChipGroup — Multi/single selectable topic chips with animated check_stroke marks,
// "+N more" / "Show less" overflow collapse, arrow-key navigation, and live-filtered resource story.
// Delegates directly to `kui::form_choices_render` (`primitives/form_choices.k`).
// Exact 1:1 port of KUI registry/src/components/chip_group.rs & apps/story/src/family_story/forms.rs.

namespace kui_chip_group;

import std;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.form_chrome;
import primitives.form_choices;

enum Arrangement {
    Radio,
    Segments,
    Chips,
    Multi,
}

struct ChipGroupLayout {}

struct SelectionChanged {
    mask: u64 = 0,
    changed: bool = false,
}

struct ChipGroup {
    id_str: const u8[:],
    label: const u8[:],
    selected_mask: u64 = 0,
    single_mode: bool = false,
    expanded: bool = false,
    limit: i64 = 6,
    choices: kui::FormChoices = kui::FormChoices { id_str: "", label: "", .. },
}

fn new(id: const u8[:] = "topics", label: const u8[:] = "Topics") -> ChipGroup {
    ChipGroup {
        id_str: id,
        label: label,
        selected_mask: 0,
        single_mode: false,
        expanded: false,
        limit: 6,
        choices: kui::form_choices_new(id, label, kui::ChoiceArrangement.Chips),
    }
}

fn with_description(cg: ChipGroup&, description: const u8[:]) -> ChipGroup& {
    cg.choices.description = description;
    return cg;
}

fn with_visible_limit(cg: ChipGroup&, limit: i64) -> ChipGroup& {
    cg.limit = max(1, limit);
    cg.choices.limit = cg.limit;
    return cg;
}

fn with_multiple(cg: ChipGroup&, multiple: bool) -> ChipGroup& {
    let _ = cg.set_multiple(multiple);
    return cg;
}

fn set_selected(cg: ChipGroup&, items: const kui::FormOption[:], keys: const (const u8[:])[:]) {
    if cg.choices.id_str.len == 0 {
        cg.choices = kui::form_choices_new(cg.id_str, cg.label, kui::ChoiceArrangement.Chips);
    }
    cg.choices.one_chip = cg.single_mode;
    kui::set_selected_keys(cg.choices, items, keys);
    cg.sync_mask();
}

fn with_selected(cg: ChipGroup&, items: const kui::FormOption[:], keys: const (const u8[:])[:]) -> ChipGroup& {
    cg.set_selected(items, keys);
    return cg;
}

fn sync_mask(cg: ChipGroup&) {
    var mask: u64 = 0;
    var i: i64 = 0;
    while i < cg.choices.slots.len && i < 63 {
        if cg.choices.slots[i].selected {
            mask |= (1 as u64) << (i as u64);
        }
        i += 1;
    }
    cg.selected_mask = mask;
}

fn set_multiple(cg: ChipGroup&, multiple: bool) -> bool {
    cg.single_mode = !multiple;
    let changed = kui::set_multiple(cg.choices, multiple);
    cg.sync_mask();
    changed
}

fn clear(cg: ChipGroup&) -> bool {
    cg.selected_mask = 0;
    kui::clear(cg.choices)
}

fn selected(cg: const ChipGroup&) -> i64[>..] {
    kui::selected_indices(cg.choices)
}

fn is_selected_index(cg: const ChipGroup&, idx: i64) -> bool {
    idx >= 0 && idx < cg.choices.slots.len && cg.choices.slots[idx].selected
}

fn render(cg: ChipGroup&, ui: kui_ui::Ui&, items: const kui::FormOption[:]) -> kui_ui::El, SelectionChanged {
    if cg.choices.id_str.len == 0 {
        cg.choices = kui::form_choices_new(cg.id_str, cg.label, kui::ChoiceArrangement.Chips);
    }
    cg.choices.arrangement = kui::ChoiceArrangement.Chips;
    cg.choices.label = cg.label;
    cg.choices.one_chip = cg.single_mode;
    cg.choices.expanded = cg.expanded;
    cg.choices.limit = max(1, cg.limit);

    let el, changed = kui::form_choices_render(cg.choices, ui, items);
    cg.expanded = cg.choices.expanded;
    cg.single_mode = cg.choices.one_chip;
    cg.sync_mask();

    return kui_ui::El { idx: el.idx, ui: ui }, SelectionChanged { mask: cg.selected_mask, changed: changed };
}

struct TopicResource {
    title_en: const u8[:],
    title_zh: const u8[:],
    tag0: const u8[:],
    tag1: const u8[:] = "",
    tag2: const u8[:] = "",
}

fn resource_matches(res: TopicResource, cg: const ChipGroup&, items: const kui::FormOption[:]) -> bool {
    var any_sel = false;
    var i: i64 = 0;
    while i < items.len && i < cg.choices.slots.len {
        if cg.choices.slots[i].selected {
            any_sel = true;
            let k = items[i].value;
            if k == res.tag0 || (res.tag1.len > 0 && k == res.tag1) || (res.tag2.len > 0 && k == res.tag2) {
                return true;
            }
        }
        i += 1;
    }
    !any_sel
}

fn topic_label(items: const kui::FormOption[:], key: const u8[:]) -> const u8[:] {
    var i: i64 = 0;
    while i < items.len {
        if items[i].value == key { return items[i].label; }
        i += 1;
    }
    key
}

struct ChipDemoSlot {
    selected: bool[11] = [false; 11],
    marks: kui_ui::Slide[11] = [kui_ui::Slide { omega: 20.14 }; 11],
    single_mode: bool = false,
    expanded: bool = false,
    active: i64 = 2,
}

var cg_demo_slots: ChipDemoSlot[24] = [ChipDemoSlot {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let slot_idx = max(0, min(23, ui.preview_slot));
    let st .= cg_demo_slots[slot_idx];

    let base_demo = kui_ui::eid_hash("demo:chip-group");
    let any_id = kui_ui::eid_child(base_demo, "any-topic");
    let one_id = kui_ui::eid_child(base_demo, "one-topic");
    let clr_id = kui_ui::eid_child(base_demo, "clear-filters");

    let items: kui::FormOption[11] = [
        kui::FormOption { value: "typography", label: kui::tr(ui, "Typography", "排版") },
        kui::FormOption { value: "color", label: kui::tr(ui, "Color", "色彩") },
        kui::FormOption { value: "motion", label: kui::tr(ui, "Motion", "动效") },
        kui::FormOption { value: "accessibility", label: kui::tr(ui, "Accessibility", "无障碍") },
        kui::FormOption { value: "layout", label: kui::tr(ui, "Layout", "布局") },
        kui::FormOption { value: "components", label: kui::tr(ui, "Components", "组件") },
        kui::FormOption { value: "systems", label: kui::tr(ui, "Systems", "系统") },
        kui::FormOption { value: "writing", label: kui::tr(ui, "Writing", "写作") },
        kui::FormOption { value: "research", label: kui::tr(ui, "Research", "研究") },
        kui::FormOption { value: "brand", label: kui::tr(ui, "Brand", "品牌") },
        kui::FormOption { value: "icons", label: kui::tr(ui, "Icons", "图标") },
    ];

    if ui.begin_demo("demo:chip-group:session") {
        var k: i64 = 0;
        while k < 11 {
            st.selected[k] = k == 2;
            st.marks[k] = kui_ui::slide_snappy(if k == 2 { 1.0 } else { 0.0 });
            k += 1;
        }
        st.single_mode = false;
        st.expanded = false;
        st.active = 2;
    }

    var cg = new("topics", kui::tr(ui, "Topics", "主题"));
    cg.single_mode = st.single_mode;
    cg.expanded = st.expanded;
    cg.choices.one_chip = st.single_mode;
    cg.choices.expanded = st.expanded;
    cg.choices.active = st.active;
    kui::form_choices_sync(cg.choices, items);
    var si: i64 = 0;
    while si < 11 {
        cg.choices.slots[si].selected = st.selected[si];
        cg.choices.slots[si].mark = st.marks[si];
        si += 1;
    }
    cg.sync_mask();

    if ui.was_clicked(any_id) { let _ = cg.set_multiple(true); }
    if ui.was_clicked(one_id) { let _ = cg.set_multiple(false); }
    if ui.was_clicked(clr_id) { let _ = cg.clear(); }

    let chips_el, _ = cg.render(ui, items);

    st.single_mode = cg.single_mode;
    st.expanded = cg.expanded;
    st.active = cg.choices.active;
    si = 0;
    while si < 11 && si < cg.choices.slots.len {
        st.selected[si] = cg.choices.slots[si].selected;
        st.marks[si] = cg.choices.slots[si].mark;
        si += 1;
    }

    let any_lbl = kui::tr(ui, "Any topic", "任意主题");
    let one_lbl = kui::tr(ui, "One topic", "单一主题");
    let clr_lbl = kui::tr(ui, "Clear filters", "清空筛选");

    var any_btn = kui::form_button(ui, any_id, any_lbl);
    if !cg.single_mode { any_btn = any_btn.bg(p.hover); }
    var one_btn = kui::form_button(ui, one_id, one_lbl);
    if cg.single_mode { one_btn = one_btn.bg(p.hover); }
    let clr_btn = kui::form_button(ui, clr_id, clr_lbl).text_color(p.secondary);

    let actions = kui::form_row(ui, 5.0)
        .w_full()
        .flex_wrap()
        .child(any_btn)
        .child(one_btn)
        .child(clr_btn);

    // 7-item bilingual live-filtered resource list matching Rust forms.rs:766-833
    let resources: TopicResource[7] = [
        TopicResource {
            title_en: "Spring curves and reduced motion",
            title_zh: "弹簧曲线与减弱动效",
            tag0: "motion",
            tag1: "accessibility",
        },
        TopicResource {
            title_en: "Modular type scale and optical rhythm",
            title_zh: "模块化字阶与视觉韵律",
            tag0: "typography",
            tag1: "layout",
        },
        TopicResource {
            title_en: "Perceptual contrast and neutral palettes",
            title_zh: "感知对比度与中性色板",
            tag0: "color",
            tag1: "accessibility",
        },
        TopicResource {
            title_en: "Composable form control primitives",
            title_zh: "可组合表单控件原语",
            tag0: "components",
            tag1: "systems",
        },
        TopicResource {
            title_en: "Fluid breakpoints and density rules",
            title_zh: "流式断点与密度规则",
            tag0: "layout",
            tag1: "systems",
        },
        TopicResource {
            title_en: "Microcopy guidelines for empty states",
            title_zh: "空状态微文案指南",
            tag0: "writing",
            tag1: "research",
        },
        TopicResource {
            title_en: "Transition timing for direct manipulation",
            title_zh: "直接操控的过渡时机",
            tag0: "motion",
            tag1: "components",
        },
    ];

    var list_panel = kui::form_panel(ui)
        .id_u64(kui_ui::eid_child(base_demo, "resources"))
        .w_full()
        .max_w(510.0)
        .gap(0.0);

    var match_count: i64 = 0;
    var ri: i64 = 0;
    while ri < 7 {
        let res = resources[ri];
        if resource_matches(res, cg, items) {
            var tag_text: u8[>..] = [];
            tag_text.append(topic_label(items, res.tag0));
            if res.tag1.len > 0 {
                tag_text.append(" · ");
                tag_text.append(topic_label(items, res.tag1));
            }
            if res.tag2.len > 0 {
                tag_text.append(" · ");
                tag_text.append(topic_label(items, res.tag2));
            }
            var row = kui::form_row(ui, 8.0)
                .w_full()
                .justify_between()
                .px_pad(6.0)
                .py_pad(8.0)
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, res.title_en, res.title_zh))
                        .flex_1()
                        .min_w_0()
                        .text_size(14.0)
                        .text_color(p.ink)
                        .truncate()
                )
                .child(
                    kui_ui::text_el(ui, tag_text)
                        .flex_none()
                        .text_size(12.0)
                        .text_color(p.faint)
                        .whitespace_nowrap()
                );
            if match_count > 0 {
                row = row.border_t_1().border_color(p.line);
            }
            list_panel = list_panel.child(row);
            match_count += 1;
        }
        ri += 1;
    }

    if match_count == 0 {
        list_panel = list_panel.child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(6.0)
                .py_pad(12.0)
                .child(kui::form_hint(ui, kui::tr(ui, "No matching resources", "没有匹配的资源")))
        );
    }

    kui::form_section(ui, 520.0)
        .gap(12.0)
        .child(chips_el)
        .child(actions)
        .child(list_panel)
}
