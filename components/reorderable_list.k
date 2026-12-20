// ReorderableList — Draggable ordered list with floating drag ghost,
// spring-animated slot preview, and equivalent keyboard Up/Down pathway.
// Pure-K port of KUI registry/src/components/reorderable_list.rs + family_story/navigation.rs.

namespace kui_reorderable_list;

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
import primitives.glyph;

struct OrderedItem {
    id: u8[..48] = [],
    title: u8[..96] = [],
    detail: u8[..96] = [],
}

struct DragRow {
    active: bool = false,
    from_slot: i64 = -1,
    to_slot: i64 = -1,
    item_idx: i64 = -1,
    curr_x: f32 = 0.0,
    curr_y: f32 = 0.0,
}

struct OrderChanged {
    fired: bool = false,
    count: i64 = 0,
}

struct ReorderableList {
    id_str: const u8[:] = "reorderable-list",
    items: OrderedItem[..32] = [],
    order: i64[..32] = [],
    slides: kui_ui::Slide[..32] = [],
    drag: DragRow = DragRow {},
    changed: bool = false,
}

fn copy48(s: const u8[:]) -> u8[..48] {
    var out: u8[..48] = [];
    let lim = min(s.len, 48);
    if lim > 0 { out.append(s[0..lim]); }
    out
}

fn copy96(s: const u8[:]) -> u8[..96] {
    var out: u8[..96] = [];
    let lim = min(s.len, 96);
    if lim > 0 { out.append(s[0..lim]); }
    out
}

fn item_new(id: const u8[:], title: const u8[:], detail: const u8[:]) -> OrderedItem {
    OrderedItem { id: copy48(id), title: copy96(title), detail: copy96(detail) }
}

fn new_with_items(id: const u8[:], items_in: const OrderedItem[:]) -> ReorderableList {
    var rl = ReorderableList { id_str: id, .. };
    let n = min(items_in.len, 32);
    var i: i64 = 0;
    while i < n {
        rl.items.push(items_in[i]);
        rl.order.push(i);
        rl.slides.push(kui_ui::slide_new(i));
        i += 1;
    }
    rl
}

fn demo_items(ui: const kui_ui::Ui&) -> OrderedItem[..32] {
    var out: OrderedItem[..32] = [];
    out.push(item_new("brief", kui::tr(ui, "Clarify onboarding", "梳理入门流程"), kui::tr(ui, "Product brief", "产品简报")));
    out.push(item_new("empty", kui::tr(ui, "Review empty states", "评审空状态"), kui::tr(ui, "Design system", "设计系统")));
    out.push(item_new("ship", kui::tr(ui, "Ship the update", "发布更新"), kui::tr(ui, "Release checklist", "发布检查清单")));
    out
}

fn new(id: const u8[:] = "reorderable-list") -> ReorderableList {
    let items: OrderedItem[3] = [
        item_new("brief", "Clarify onboarding", "Product brief"),
        item_new("empty", "Review empty states", "Design system"),
        item_new("ship", "Ship the update", "Release checklist"),
    ];
    new_with_items(id, items)
}

fn item_id_at(rl: const ReorderableList&, slot: i64) -> const u8[:] {
    if slot < 0 || slot >= rl.order.len { return ""; }
    let idx = rl.order[slot];
    if idx < 0 || idx >= rl.items.len { return ""; }
    rl.items[idx].id[..]
}

fn move_to(rl: ReorderableList&, ui: kui_ui::Ui&, from: i64, to: i64) {
    let n = rl.order.len;
    if from < 0 || from >= n || to < 0 || to >= n || from == to { return; }
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let moved = rl.order[from];
    if from < to {
        var i = from;
        while i < to {
            rl.order[i] = rl.order[i + 1];
            i += 1;
        }
    } else {
        var i = from;
        while i > to {
            rl.order[i] = rl.order[i - 1];
            i -= 1;
        }
    }
    rl.order[to] = moved;
    var at: i64 = 0;
    while at < n {
        let idx = rl.order[at];
        rl.slides[idx].duration(at, 0.26, rm);
        at += 1;
    }
    rl.changed = true;
}

fn format_rank(n: i64) -> u8[..16] {
    var buf: u8[..16] = [];
    if n < 10 {
        buf.append("0");
    }
    buf.append(str(n));
    buf
}

fn render(rl: ReorderableList&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let still = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(rl.id_str);
    let rows_id = kui_ui::eid_child(base, "rows");
    let origin_id = kui_ui::eid_child(base, "ghost-origin");
    let n = rl.order.len;
    rl.changed = false;

    // Handle keyboard Up/Down reordering on focused grip handle (break immediately after moving!)
    var slot: i64 = 0;
    while slot < n {
        let item_idx = rl.order[slot];
        let handle_id = kui_ui::eid_index(kui_ui::eid_child(base, "handle"), item_idx);
        if ui.is_focused(handle_id) {
            if ui.key_pressed_named("Up") && slot > 0 {
                move_to(rl, ui, slot, slot - 1);
                ui.set_focus(handle_id, true);
                break;
            } else if ui.key_pressed_named("Down") && slot + 1 < n {
                move_to(rl, ui, slot, slot + 1);
                ui.set_focus(handle_id, true);
                break;
            }
        }
        slot += 1;
    }

    // Start pointer drag from any grip handle
    if !rl.drag.active && ui.mouse_down_left {
        var ds: i64 = 0;
        while ds < n {
            let item_idx = rl.order[ds];
            let handle_id = kui_ui::eid_index(kui_ui::eid_child(base, "handle"), item_idx);
            if ui.pressed_eid == handle_id || ui.dragging_eid == handle_id {
                rl.drag.active = true;
                rl.drag.from_slot = ds;
                rl.drag.to_slot = ds;
                rl.drag.item_idx = item_idx;
                rl.drag.curr_x = ui.mouse_pos.x;
                rl.drag.curr_y = ui.mouse_pos.y;
                break;
            }
            ds += 1;
        }
    }

    // Update or finish active pointer drag
    let rows_b = ui.bounds_of(rows_id);
    if rl.drag.active {
        if ui.mouse_down_left {
            rl.drag.curr_x = ui.mouse_pos.x;
            rl.drag.curr_y = ui.mouse_pos.y;
            let from = rl.drag.from_slot;
            var to = from;
            if rows_b.size.height > 1.0 && rows_b.contains(ui.mouse_pos) {
                let raw_slot = floor(((ui.mouse_pos.y - rows_b.origin.y) / 66.0) as f64) as i64;
                to = max(0, min(n - 1, raw_slot));
            }
            if to != rl.drag.to_slot {
                rl.drag.to_slot = to;
                var si: i64 = 0;
                while si < n {
                    let idx = rl.order[si];
                    var dest = si;
                    if si == from { dest = to; }
                    else if from < si && si <= to { dest = si - 1; }
                    else if to <= si && si < from { dest = si + 1; }
                    rl.slides[idx].duration(dest, 0.22, still);
                    si += 1;
                }
            }
        } else {
            let from = rl.drag.from_slot;
            let to = rl.drag.to_slot;
            rl.drag.active = false;
            rl.drag.from_slot = -1;
            rl.drag.to_slot = -1;
            rl.drag.item_idx = -1;
            if from >= 0 && to >= 0 && from != to {
                move_to(rl, ui, from, to);
            } else {
                var ci: i64 = 0;
                while ci < n {
                    let idx = rl.order[ci];
                    rl.slides[idx].duration(ci, 0.24, still);
                    ci += 1;
                }
            }
        }
    }

    let fit_w: f32 = max(1.0, min(460.0, ui.viewport_w - 24.0));
    var root = kui_ui::div(ui)
        .id_u64(rows_id)
        .relative()
        .w(fit_w)
        .flex_col()
        .gap(8.0);

    var anim_active = false;
    var ri: i64 = 0;
    while ri < n {
        let item_idx = rl.order[ri];
        let it = rl.items[item_idx];
        let pos_val, pos_act = rl.slides[item_idx].value(still);
        if pos_act { anim_active = true; }
        let offset_y: f32 = (pos_val - ri) * 66.0;
        let rank_buf = format_rank(ri + 1);
        let row_id = kui_ui::eid_index(kui_ui::eid_child(base, "row"), item_idx);
        let handle_id = kui_ui::eid_index(kui_ui::eid_child(base, "handle"), item_idx);
        let is_drop_target = rl.drag.active && rl.drag.to_slot == ri;

        root = root.child(
            kui_ui::div(ui)
                .id_u64(row_id)
                .relative()
                .top(offset_y)
                .w_full()
                .h(58.0)
                .px_pad(12.0)
                .gap(12.0)
                .rounded(r)
                .bg(p.panel)
                .border_1()
                .border_color(if is_drop_target { p.secondary } else { p.line })
                .flex_row()
                .items_center()
                .child(
                    kui_ui::div(ui)
                        .id_u64(handle_id)
                        .role(kgpui::Role.Button)
                        .aria_label(it.title[..])
                        .tab_index(0)
                        .size(38.0)
                        .flex_none()
                        .rounded(r)
                        .bg(p.stage)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .cursor_grab()
                        .hover_bg(p.hover)
                        .active_bg(p.line)
                        .focus_ring(p.focus)
                        .child(kui::glyph_icon(ui, kui::Glyph.Menu, 16.0, p.secondary))
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_col()
                        .child(
                            kui_ui::text_el(ui, it.title[..])
                                .text_size(14.0)
                                .text_color(p.ink)
                                .truncate()
                        )
                        .child(
                            kui_ui::text_el(ui, it.detail[..])
                                .text_size(12.0)
                                .text_color(p.secondary)
                                .truncate()
                        )
                )
                .child(
                    kui_ui::text_el(ui, rank_buf[..])
                        .text_size(13.0)
                        .text_color(p.faint)
                        .whitespace_nowrap()
                )
        );
        ri += 1;
    }

    if anim_active { ui.request_animation_frame(); }

    // Floating drag Ghost overlay matching Rust `Ghost` (`panel(cx).p_2().child(label)`)
    if rl.drag.active && rl.drag.item_idx >= 0 && rl.drag.item_idx < rl.items.len {
        var ox: f32 = 0.0;
        var oy: f32 = 0.0;
        let ost = ui.states.get(origin_id);
        if ost != null {
            ox = ost.bounds.origin.x;
            oy = ost.bounds.origin.y;
        } else {
            ox = rows_b.origin.x;
            oy = rows_b.origin.y;
        }
        let ghost_lbl = rl.items[rl.drag.item_idx].title[..];
        let ghost = kui_ui::div(ui)
            .overlay()
            .absolute()
            .left(rl.drag.curr_x + 10.0 - ox)
            .top(rl.drag.curr_y - 18.0 - oy)
            .p(8.0)
            .rounded(r)
            .bg(p.panel)
            .text_color(p.ink)
            .border_1()
            .border_color(p.line)
            .shadow_md()
            .child(kui_ui::text_el(ui, ghost_lbl).text_size(13.0).text_color(p.ink).whitespace_nowrap());
        let origin_wrap = kui_ui::div(ui)
            .id_u64(origin_id)
            .absolute()
            .left(0.0)
            .top(0.0)
            .size(0.0)
            .child(ghost);
        root = root.child(origin_wrap);
    }

    root
}

fn render_with_event(rl: ReorderableList&, ui: kui_ui::Ui&) -> kui_ui::El, OrderChanged {
    let el = render(rl, ui);
    return el, OrderChanged { fired: rl.changed, count: rl.order.len };
}

var g_rl: ReorderableList = ReorderableList {};

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let its = demo_items(ui);
    if ui.begin_demo("demo:reorderable-list", true) {
        g_rl = new_with_items("demo-reorderable-list", its[..]);
    } else if g_rl.items.len == its.len {
        var i: i64 = 0;
        while i < its.len {
            g_rl.items[i] = its[i];
            i += 1;
        }
    }
    render(g_rl, ui)
}
