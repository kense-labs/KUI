// GlassMenu — Data-driven frosted glass floating menu with trigger-to-panel geometry morphing,
// MenuAlign placement & flip-above viewport clamping, single-level submenu drill-in, host-owned checkable items,
// sliding highlight pill, outside-click dismissal, full keyboard navigation, and focus restoration.
// Source-to-source pure-K port of KUI registry/src/components/glass_menu.rs, primitives/menu.rs,
// and apps/story/src/extra_story/inputs.rs.

namespace kui_glass_menu;

import std;
import math;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.draw;
import engine.path;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.menu;

struct GlassMenuItem {
    id: const u8[:],
    label: const u8[:],
    has_icon: bool = false,
    icon: kui::Glyph = kui::Glyph.More,
    shortcut: const u8[:] = "",
    checkable: bool = false,
    checked: bool = false,
    disabled: bool = false,
    danger: bool = false,
    keep_open: bool = false,
    separator_before: bool = false,
    is_group_header: bool = false,
    child_start: i64 = 0,
    child_count: i64 = 0,
}

struct GlassMenuGroup {
    label: const u8[:] = "",
    start_idx: i64 = 0,
    count: i64 = 0,
}

struct GlassMenuSelected {
    id: u8[..64] = [],
    fired: bool = false,
    has_checked: bool = false,
    checked: bool = false,
}

struct CheckedOverride {
    id: u8[..48] = [],
    checked: bool = false,
}

struct GlassMenu {
    id_str: const u8[:],
    title: const u8[:],
    align: kui::MenuAlign = kui::MenuAlign.End,
    width: f32 = 256.0,
    open: bool = false,
    submenu_parent: i64 = -1, // index in root items, or -1 at root
    active: i64 = -1,         // index in active displayed list
    submenu_dir: f32 = 1.0,
    appear: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    highlight: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    rows_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    sub_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    // Host-owned checked overrides keyed by item id (single final resizable field)
    checked_overrides: CheckedOverride[>..] = [],
}

fn new(id: const u8[:] = "glass-actions", title: const u8[:] = "Pool house") -> GlassMenu {
    GlassMenu {
        id_str: id,
        title: title,
        align: kui::MenuAlign.End,
        width: 256.0,
        open: false,
        submenu_parent: -1,
        active: -1,
        submenu_dir: 1.0,
        appear: kui_ui::slide_snappy(0.0),
        highlight: kui_ui::slide_snappy(0.0),
        rows_clock: kui_ui::phase_clock_new(),
        sub_clock: kui_ui::phase_clock_new(),
        checked_overrides: [],
    }
}

fn clone_glass_menu(gm: const GlassMenu&) -> GlassMenu {
    var out = GlassMenu {
        id_str: gm.id_str,
        title: gm.title,
        align: gm.align,
        width: gm.width,
        open: gm.open,
        submenu_parent: gm.submenu_parent,
        active: gm.active,
        submenu_dir: gm.submenu_dir,
        appear: gm.appear,
        highlight: gm.highlight,
        rows_clock: gm.rows_clock,
        sub_clock: gm.sub_clock,
        checked_overrides: [],
    };
    out.checked_overrides.resize(gm.checked_overrides.len, CheckedOverride {});
    var i: i64 = 0;
    while i < gm.checked_overrides.len {
        out.checked_overrides[i] = gm.checked_overrides[i];
        i += 1;
    }
    out
}

fn with_align(gm: GlassMenu, align: kui::MenuAlign) -> GlassMenu {
    var out = clone_glass_menu(gm);
    out.align = align;
    out
}

fn with_width(gm: GlassMenu, w: f32) -> GlassMenu {
    let clamped = if is_finite(w) { kui_ui::clampf(w, 160.0, 480.0) } else { 256.0 };
    var out = clone_glass_menu(gm);
    out.width = clamped;
    out
}

fn is_open(gm: const GlassMenu&) -> bool { gm.open }

fn set_checked(gm: GlassMenu&, item_id: const u8[:], checked: bool) {
    var i: i64 = 0;
    while i < gm.checked_overrides.len {
        if gm.checked_overrides[i].id[0..gm.checked_overrides[i].id.len] == item_id {
            gm.checked_overrides[i].checked = checked;
            return;
        }
        i += 1;
    }
    var b: u8[..48] = [];
    let n = min(item_id.len, 48);
    if n > 0 { b.append(item_id[0..n]); }
    gm.checked_overrides.push(CheckedOverride { id: b, checked: checked });
}

fn is_item_checked(gm: const GlassMenu&, item: GlassMenuItem) -> bool {
    if !item.checkable { return false; }
    var i: i64 = 0;
    while i < gm.checked_overrides.len {
        if gm.checked_overrides[i].id[0..gm.checked_overrides[i].id.len] == item.id {
            return gm.checked_overrides[i].checked;
        }
        i += 1;
    }
    item.checked
}

fn ascii_lower(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn row_y_offset(list: const GlassMenuItem[:], idx: i64) -> f32 {
    var y: f32 = 0.0;
    var i: i64 = 0;
    while i < idx && i < list.len {
        if list[i].separator_before && i > 0 { y += 11.0; }
        y += if list[i].is_group_header { 28.0 } else { 36.0 };
        i += 1;
    }
    if idx < list.len && idx > 0 && list[idx].separator_before { y += 11.0; }
    y
}

fn total_list_height(list: const GlassMenuItem[:]) -> f32 {
    var h: f32 = 12.0; // top+bottom padding 6+6
    var i: i64 = 0;
    while i < list.len {
        if list[i].separator_before && i > 0 { h += 11.0; }
        h += if list[i].is_group_header { 28.0 } else { 36.0 };
        i += 1;
    }
    h
}

fn seek_enabled(list: const GlassMenuItem[:], start: i64, dir: i64, ch_filter: u8 = 0) -> i64 {
    let n = list.len;
    if n == 0 { return -1; }
    var k: i64 = 0;
    while k < n {
        let idx = ((start + dir * (k + 1)) % n + n) % n;
        let it = list[idx];
        if !it.disabled && !it.is_group_header {
            if ch_filter == 0 || (it.label.len > 0 && ascii_lower(it.label[0]) == ascii_lower(ch_filter)) {
                return idx;
            }
        }
        k += 1;
    }
    -1
}

fn move_active(gm: GlassMenu&, list: const GlassMenuItem[:], idx: i64, snap: bool, rm: bool) {
    if idx < 0 || idx >= list.len || list[idx].disabled || list[idx].is_group_header { return; }
    let y = row_y_offset(list, idx);
    if snap || gm.active < 0 { gm.highlight.reset(y); }
    else { gm.highlight.duration(y, 0.22, rm); }
    gm.active = idx;
}

fn close_menu(gm: GlassMenu&, ui: kui_ui::Ui&, trig_id: u64, rm: bool, restore_focus: bool, kb: bool) {
    if !gm.open { return; }
    gm.open = false;
    gm.submenu_parent = -1;
    gm.active = -1;
    gm.appear.duration(0.0, 0.13, rm);
    if restore_focus { ui.set_focus(trig_id, kb); }
}

fn make_selected(id: const u8[:], has_chk: bool, chk: bool) -> GlassMenuSelected {
    var b: u8[..64] = [];
    let n = min(id.len, 64);
    if n > 0 { b.append(id[0..n]); }
    GlassMenuSelected { id: b, fired: true, has_checked: has_chk, checked: chk }
}

fn build_active_list(
    gm: const GlassMenu&,
    root_items: const GlassMenuItem[:],
    sub_items: const GlassMenuItem[:],
) -> GlassMenuItem[>..] {
    var out: GlassMenuItem[>..] = [];
    if gm.submenu_parent >= 0 && gm.submenu_parent < root_items.len {
        let par = root_items[gm.submenu_parent];
        out.push(GlassMenuItem {
            id: "__back",
            label: par.label,
            has_icon: true,
            icon: kui::Glyph.Undo,
        });
        var k: i64 = 0;
        while k < par.child_count {
            let si = par.child_start + k;
            if si >= 0 && si < sub_items.len { out.push(sub_items[si]); }
            k += 1;
        }
    } else {
        var i: i64 = 0;
        while i < root_items.len {
            out.push(root_items[i]);
            i += 1;
        }
    }
    out
}

fn activate_row(
    gm: GlassMenu&,
    ui: kui_ui::Ui&,
    trig_id: u64,
    panel_id: u64,
    idx: i64,
    root_items: const GlassMenuItem[:],
    sub_items: const GlassMenuItem[:],
    rm: bool,
    from_kb: bool,
) -> GlassMenuSelected {
    var out = GlassMenuSelected {};
    if gm.submenu_parent >= 0 {
        if idx == 0 {
            gm.submenu_parent = -1;
            gm.submenu_dir = -1.0;
            gm.sub_clock.restart(rm);
            let next_list = gm.build_active_list(root_items, sub_items);
            gm.active = -1;
            if from_kb { gm.move_active(next_list, seek_enabled(next_list, -1, 1), true, rm); }
            ui.set_focus(panel_id, from_kb);
            return out;
        }
        let par = root_items[gm.submenu_parent];
        let sub_i = par.child_start + (idx - 1);
        if sub_i >= 0 && sub_i < sub_items.len {
            let it = sub_items[sub_i];
            if it.disabled || it.is_group_header { return out; }
            let cur_chk = gm.is_item_checked(it);
            out = make_selected(it.id, it.checkable, !cur_chk);
            if !it.keep_open { gm.close_menu(ui, trig_id, rm, true, from_kb); }
            else { ui.set_focus(panel_id, from_kb); }
        }
        return out;
    }
    if idx >= 0 && idx < root_items.len {
        let it = root_items[idx];
        if it.disabled || it.is_group_header { return out; }
        if it.child_count > 0 {
            gm.submenu_parent = idx;
            gm.submenu_dir = 1.0;
            gm.sub_clock.restart(rm);
            let next_list = gm.build_active_list(root_items, sub_items);
            gm.active = -1;
            if from_kb { gm.move_active(next_list, seek_enabled(next_list, -1, 1), true, rm); }
            ui.set_focus(panel_id, from_kb);
            return out;
        }
        let cur_chk = gm.is_item_checked(it);
        out = make_selected(it.id, it.checkable, !cur_chk);
        if !it.keep_open { gm.close_menu(ui, trig_id, rm, true, from_kb); }
        else { ui.set_focus(panel_id, from_kb); }
    }
    out
}

fn render(
    gm: GlassMenu&,
    ui: kui_ui::Ui&,
    root_items: const GlassMenuItem[:],
    sub_items: const GlassMenuItem[:],
) -> kui_ui::El, GlassMenuSelected {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(gm.id_str);
    let trig_id = kui_ui::eid_child(base, "glass-menu-trigger");
    let panel_id = kui_ui::eid_child(base, "panel");

    var out = GlassMenuSelected {};
    let active_list = gm.build_active_list(root_items, sub_items);
    let trig_b = ui.bounds_of(trig_id);
    let panel_b = ui.bounds_of(panel_id);

    // Opening from closed via trigger click or keyboard Down/Up/Return/Space on focused trigger
    let trig_focused = ui.is_focused(trig_id);
    if !gm.open {
        var kb_open = false;
        var open_up = false;
        if trig_focused {
            var ki: i64 = 0;
            while ki < ui.events.len {
                let kev = ui.events[ki];
                if kev.kind == kui_ui::UiEventKind.KeyDown {
                    let k = ui.event_key_name(kev);
                    if k == "Down" || k == "Return" || k == "Enter" || k == "Space" || k == " " {
                        kb_open = true;
                        break;
                    } else if k == "Up" {
                        kb_open = true;
                        open_up = true;
                        break;
                    }
                }
                ki += 1;
            }
        }
        if kb_open || ui.was_clicked(trig_id) {
            gm.open = true;
            gm.submenu_parent = -1;
            gm.active = -1;
            gm.appear.duration(1.0, 0.36, rm);
            gm.rows_clock.restart(rm);
            let start_list = gm.build_active_list(root_items, sub_items);
            if kb_open {
                let first = seek_enabled(start_list, if open_up { 0 } else { -1 }, if open_up { -1 } else { 1 });
                gm.move_active(start_list, first, true, rm);
            }
            ui.set_focus(panel_id, kb_open);
        }
    } else {
        // Click outside closes immediately without stealing focus
        if trig_b.size.width > 1.0 && panel_b.size.width > 1.0 && ui.mouse_down_outside2(trig_b, panel_b) {
            gm.close_menu(ui, trig_id, rm, false, false);
        } else if ui.was_clicked(trig_id) && !ui.was_clicked_keyboard(trig_id) {
            gm.close_menu(ui, trig_id, rm, true, false);
        } else {
            // Pointer hover (only on MouseMove) & clicks on displayed items
            let moved = ui.has_mouse_move();
            var j: i64 = 0;
            while j < active_list.len {
                let it = active_list[j];
                if !it.disabled && !it.is_group_header {
                    let rid = kui_ui::eid_child(panel_id, it.id);
                    if moved && ui.is_hovered(rid) && gm.active != j {
                        gm.move_active(active_list, j, false, rm);
                    }
                    if ui.was_clicked(rid) {
                        out = gm.activate_row(ui, trig_id, panel_id, j, root_items, sub_items, rm, ui.was_clicked_keyboard(rid));
                        break;
                    }
                }
                j += 1;
            }

            // Full keyboard navigation while open
            if gm.open && !out.fired {
                var ki: i64 = 0;
                while ki < ui.events.len {
                    let kev = ui.events[ki];
                    if kev.kind == kui_ui::UiEventKind.KeyDown {
                        let k = ui.event_key_name(kev);
                        if k == "Escape" {
                            // Escape ALWAYS closes menu (even from submenu) & restores focus to trigger!
                            gm.close_menu(ui, trig_id, rm, true, true);
                            break;
                        } else if k == "Tab" {
                            gm.close_menu(ui, trig_id, rm, false, true);
                            break;
                        } else if k == "Down" {
                            let nxt = seek_enabled(active_list, gm.active, 1);
                            gm.move_active(active_list, nxt, true, rm);
                            ui.set_focus(panel_id, true);
                        } else if k == "Up" {
                            let nxt = seek_enabled(active_list, max(gm.active, 0), -1);
                            gm.move_active(active_list, nxt, true, rm);
                            ui.set_focus(panel_id, true);
                        } else if k == "Home" {
                            gm.move_active(active_list, seek_enabled(active_list, -1, 1), true, rm);
                            ui.set_focus(panel_id, true);
                        } else if k == "End" {
                            gm.move_active(active_list, seek_enabled(active_list, 0, -1), true, rm);
                            ui.set_focus(panel_id, true);
                        } else if k == "Right" {
                            if gm.submenu_parent < 0 && gm.active >= 0 && gm.active < root_items.len
                                && !root_items[gm.active].disabled && root_items[gm.active].child_count > 0
                            {
                                gm.submenu_parent = gm.active;
                                gm.submenu_dir = 1.0;
                                gm.sub_clock.restart(rm);
                                let next_list = gm.build_active_list(root_items, sub_items);
                                gm.active = -1;
                                gm.move_active(next_list, seek_enabled(next_list, -1, 1), true, rm);
                                ui.set_focus(panel_id, true);
                            }
                        } else if k == "Left" {
                            if gm.submenu_parent >= 0 {
                                let prev_par = gm.submenu_parent;
                                gm.submenu_parent = -1;
                                gm.submenu_dir = -1.0;
                                gm.sub_clock.restart(rm);
                                let next_list = gm.build_active_list(root_items, sub_items);
                                gm.active = -1;
                                gm.move_active(next_list, prev_par, true, rm);
                                ui.set_focus(panel_id, true);
                            }
                        } else if k == "Return" || k == "Enter" || k == "Space" || k == " " {
                            let target_idx = if gm.active >= 0 { gm.active } else { seek_enabled(active_list, -1, 1) };
                            if target_idx >= 0 {
                                out = gm.activate_row(ui, trig_id, panel_id, target_idx, root_items, sub_items, rm, true);
                                break;
                            }
                        } else if k.len == 1 && !kev.ctrl && !kev.meta && !kev.alt && k[0] >= 33 && k[0] <= 126 {
                            let found = seek_enabled(active_list, gm.active, 1, k[0]);
                            if found >= 0 {
                                gm.move_active(active_list, found, true, rm);
                                ui.set_focus(panel_id, true);
                            }
                        }
                    }
                    ki += 1;
                }
            }
        }
    }

    // Recompute displayed list after state transitions
    let display_list = gm.build_active_list(root_items, sub_items);

    let a_raw, aa = gm.appear.value(rm);
    let appear_t = kui_ui::clamp01(a_raw);
    let hi_y, ha = gm.highlight.value(rm);
    let row_age, ra = gm.rows_clock.time(0.35, rm);
    let sub_age, sa = gm.sub_clock.time(0.22, rm);
    var sub_dx: f32 = 0.0;
    var sub_alpha: f32 = 1.0;
    if sa {
        let st = kui_ui::ease(sub_age / 0.22);
        sub_dx = gm.submenu_dir * 18.0 * (1.0 - st);
        sub_alpha = st;
    }
    if (aa || ha || ra || sa) && !rm { ui.request_animation_frame(); }

    // Trigger: ALWAYS Glyph.Down, bg 0.85, border p.line, NO trigger shadow
    let trigger = kui_ui::div(ui)
        .id_u64(trig_id)
        .role(kgpui::Role.Button)
        .aria_label(gm.title)
        .expanded(gm.open)
        .tab_index(0)
        .h(40.0).pl(12.0).pr(14.0).flex_none()
        .rounded(r)
        .bg(p.panel.opacity(0.85))
        .border_1().border_color(p.line)
        .flex_row().items_center().gap(8.0)
        .cursor_pointer().focus_ring(p.focus)
        .child(kui_ui::text_el(ui, gm.title).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
        .child(kui::glyph_icon(ui, kui::Glyph.Down, 14.0, p.secondary));

    var root = kui_ui::div(ui)
        .id_u64(base)
        .relative()
        .flex_col().items_start()
        .child(trigger);

    if gm.open || appear_t > 0.01 {
        let dark = ui.dark_mode;
        let target_w = min(gm.width, max(160.0, ui.viewport_w - 16.0));
        let full_h = total_list_height(display_list);
        let target_h = min(full_h, max(72.0, ui.viewport_h - 16.0));

        // Placement with MenuAlign + flip-above + viewport clamping
        let has_tb = trig_b.size.width > 1.0;
        let ax = if has_tb { trig_b.origin.x } else { 0.0 };
        let ay = if has_tb { trig_b.origin.y } else { 0.0 };
        let aw = if has_tb { trig_b.size.width } else { 120.0 };
        let ah = if has_tb { trig_b.size.height } else { 40.0 };

        var dst_x = ax;
        if gm.align == kui::MenuAlign.End { dst_x = ax + aw - target_w; }
        else if gm.align == kui::MenuAlign.Center { dst_x = ax + (aw - target_w) * 0.5; }
        dst_x = kui_ui::clampf(dst_x, 8.0, max(8.0, ui.viewport_w - target_w - 8.0));

        var dst_y = ay + ah + 8.0;
        if dst_y + target_h > ui.viewport_h - 8.0 && ay > target_h {
            dst_y = ay - target_h - 8.0;
        }
        dst_y = kui_ui::clampf(dst_y, 8.0, max(8.0, ui.viewport_h - target_h - 8.0));

        // Trigger-to-panel geometry morph interpolation
        let cur_x = if has_tb { ax + (dst_x - ax) * appear_t } else { dst_x };
        let cur_y = if has_tb { ay + (dst_y - ay) * appear_t } else { dst_y };
        let cur_w = if has_tb { aw + (target_w - aw) * appear_t } else { target_w };
        let cur_h = if has_tb { ah + (target_h - ah) * appear_t } else { target_h };

        let glass_bg = p.panel.opacity(if dark { 0.56 } else { 0.62 });
        let panel_sh = kui_ui::box_shadow(
            kgpui::black().opacity(if dark { 0.48 } else { 0.22 }),
            kui_ui::point(0.0, 14.0),
            34.0,
        );

        var content = kui_ui::div(ui)
            .relative().left(sub_dx)
            .w_full().opacity(sub_alpha)
            .flex_col();

        // Sliding active highlight pill (accent or danger tint)
        if gm.active >= 0 && gm.active < display_list.len && !display_list[gm.active].is_group_header {
            let act_danger = display_list[gm.active].danger;
            let hi_bg = if act_danger {
                p.danger.opacity(if dark { 0.24 } else { 0.14 })
            } else {
                p.bright.opacity(if dark { 0.26 } else { 0.16 })
            };
            content = content.child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_child(base, "glass-highlight"))
                    .absolute().left(0.0).right(0.0).top(hi_y).h(36.0)
                    .rounded(r)
                    .bg(hi_bg)
            );
        }

        var i: i64 = 0;
        while i < display_list.len {
            let it = display_list[i];
            if it.separator_before && i > 0 {
                content = content.child(
                    kui_ui::div(ui).ml(10.0).mr(10.0).mt(5.0).mb(5.0).h(1.0).bg(p.ink.opacity(0.09))
                );
            }
            if it.is_group_header {
                content = content.child(
                    kui_ui::div(ui).w_full().h(28.0).px_pad(10.0).flex_row().items_center()
                        .child(kui_ui::text_el(ui, it.label).text_size(12.0).text_color(p.faint).whitespace_nowrap())
                );
                i += 1;
                continue;
            }
            let rid = kui_ui::eid_child(panel_id, it.id);
            let is_chk = gm.is_item_checked(it);
            let ink = if it.danger { p.danger } else { p.ink };
            let stagger = if it.disabled { 0.4 } else { kui_ui::ease((row_age - min(i, 4) * 0.024) / 0.16) };

            var row = kui_ui::div(ui)
                .id_u64(rid)
                .role(if it.checkable { kgpui::Role.MenuItemCheckBox } else { kgpui::Role.MenuItem })
                .aria_label(it.label)
                .selected(gm.active == i)
                .disabled(it.disabled || !gm.open)
                .tab_index(-1)
                .w_full().h(36.0).flex_none().px_pad(10.0)
                .flex_row().items_center().gap(9.0)
                .opacity(stagger);
            if !it.disabled && gm.open { row = row.cursor_pointer(); }
            if it.checkable { row = row.checked(is_chk); }

            // Left icon or LEFT checkbox check mark matching menu.rs:368-370
            if it.has_icon {
                row = row.child(kui::glyph_icon(ui, it.icon, 16.0, if it.danger { ink } else { p.secondary }));
            } else if it.checkable && is_chk {
                row = row.child(kui::glyph_icon(ui, kui::Glyph.Check, 16.0, p.secondary));
            }

            row = row.child(
                kui_ui::text_el(ui, it.label)
                    .flex_1().min_w(0.0)
                    .text_size(14.0).text_color(ink).truncate()
            );

            if it.shortcut.len > 0 {
                row = row.child(kui_ui::text_el(ui, it.shortcut).text_size(11.0).text_color(p.faint).whitespace_nowrap());
            }
            if gm.submenu_parent < 0 && it.child_count > 0 {
                row = row.child(kui::glyph_icon(ui, kui::Glyph.Arrow, 14.0, p.secondary));
            }
            content = content.child(row);
            i += 1;
        }

        let panel = kui_ui::div(ui)
            .id_u64(panel_id)
            .overlay()
            .absolute()
            .left(cur_x - ax)
            .top(cur_y - ay)
            .role(kgpui::Role.Menu)
            .aria_label(gm.title)
            .tab_index(-1)
            .w(cur_w).h(cur_h).p(6.0)
            .rounded(r)
            .bg(glass_bg)
            .border_1().border_color(p.ink.opacity(0.10))
            .shadow(panel_sh)
            .overflow_hidden()
            .opacity(appear_t)
            .child(content);

        root = root.child(panel);
    }

    return root, out;
}

// Crisp architectural Pool House backdrop rendered in pure KGPUI vector geometry.
fn render_pool_house_backdrop(ui: kui_ui::Ui&, w: f32, h: f32) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    let sky_h = h * 0.50;
    pb.add_rect(0.0, 0.0, w, sky_h * 0.55);
    pb.fill_into(dl, kui_ui::rgb(0x4b8ec8));
    pb.reset();
    pb.add_rect(0.0, sky_h * 0.50, w, sky_h * 0.55);
    pb.fill_into(dl, kui_ui::rgb(0x88bce2));

    pb.reset();
    pb.move_to(kui_ui::point(0.0, sky_h));
    pb.line_to(kui_ui::point(w * 0.25, sky_h * 0.72));
    pb.line_to(kui_ui::point(w * 0.62, sky_h * 0.80));
    pb.line_to(kui_ui::point(w, sky_h * 0.64));
    pb.line_to(kui_ui::point(w, sky_h + 4.0));
    pb.line_to(kui_ui::point(0.0, sky_h + 4.0));
    pb.close();
    pb.fill_into(dl, kui_ui::rgb(0x527d6b));

    let house_x = w * 0.42;
    let house_y = h * 0.22;
    let house_w = w * 0.50;
    let house_h = h * 0.34;
    pb.reset();
    pb.add_rect(house_x, house_y, house_w, house_h);
    pb.fill_into(dl, kui_ui::rgb(0xf4ede2));

    pb.reset();
    pb.add_rect(house_x - 14.0, house_y - 10.0, house_w + 26.0, 14.0);
    pb.fill_into(dl, kui_ui::rgb(0xded2c1));

    pb.reset();
    pb.add_rect(house_x + 26.0, house_y + 24.0, house_w * 0.56, house_h - 24.0);
    pb.fill_into(dl, kui_ui::rgb(0x283842));
    pb.reset();
    pb.add_rect(house_x + 34.0, house_y + 32.0, house_w * 0.36, house_h - 32.0);
    pb.fill_into(dl, kui_ui::rgb(0xd4a46a).opacity(0.65));

    let deck_y = h * 0.54;
    pb.reset();
    pb.add_rect(0.0, deck_y, w, h - deck_y);
    pb.fill_into(dl, kui_ui::rgb(0xe8dcc9));

    let pool_x = w * 0.08;
    let pool_y = h * 0.64;
    let pool_w = w * 0.84;
    let pool_h = h * 0.28;
    pb.reset();
    pb.add_rect(pool_x, pool_y, pool_w, pool_h);
    pb.fill_into(dl, kui_ui::rgb(0x1e96a8));

    pb.reset();
    pb.add_rect(pool_x + 12.0, pool_y + 10.0, pool_w - 24.0, pool_h * 0.36);
    pb.fill_into(dl, kui_ui::rgb(0x4bc3d4).opacity(0.52));
    pb.reset();
    pb.add_rect(pool_x + pool_w * 0.14, pool_y + pool_h * 0.54, pool_w * 0.42, 6.0);
    pb.fill_into(dl, kui_ui::rgb(0xd2f5f9).opacity(0.45));
    pb.reset();
    pb.add_rect(pool_x + pool_w * 0.46, pool_y + pool_h * 0.72, pool_w * 0.34, 5.0);
    pb.fill_into(dl, kui_ui::rgb(0xd2f5f9).opacity(0.36));

    pb.reset();
    pb.add_rect(w * 0.14, deck_y + 8.0, 56.0, 14.0);
    pb.fill_into(dl, kui_ui::rgb(0xc86d4b));

    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

var g_gm_demo: GlassMenu = GlassMenu { id_str: "glass-actions", title: "Pool house", .. };
var g_gm_selected: u8[..64] = [];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let r = kui::surface_radius();

    if ui.begin_demo("demo:glass-menu", false) {
        g_gm_demo = new("glass-actions", "Pool house").with_align(kui::MenuAlign.Start);
        g_gm_selected.resize(0);
    }
    g_gm_demo.title = kui::tr(ui, "Pool house", "泳池住宅");

    let root_items: GlassMenuItem[4] = [
        GlassMenuItem { id: "copy", label: kui::tr(ui, "Copy", "复制") },
        GlassMenuItem { id: "move", label: kui::tr(ui, "Move to", "移动到"), child_start: 0, child_count: 2 },
        GlassMenuItem { id: "favorite", label: kui::tr(ui, "Favorite", "收藏"), checkable: true, checked: false, keep_open: true },
        GlassMenuItem { id: "delete", label: kui::tr(ui, "Delete", "删除"), danger: true, separator_before: true },
    ];
    let sub_items: GlassMenuItem[2] = [
        GlassMenuItem { id: "projects", label: kui::tr(ui, "Projects", "项目") },
        GlassMenuItem { id: "archive", label: kui::tr(ui, "Archive", "归档") },
    ];

    let menu_el, ev = g_gm_demo.render(ui, root_items, sub_items);
    if ev.fired {
        g_gm_selected.resize(0);
        g_gm_selected.append(ev.id);
        if ev.has_checked {
            g_gm_demo.set_checked(ev.id, ev.checked);
        }
    }

    var note_txt: u8[>..] = [];
    if g_gm_selected.len > 0 {
        note_txt.append(kui::tr(ui, "Selected", "已选择"));
        note_txt.append(": ");
        note_txt.append(g_gm_selected);
    }

    let stage_w = min(554.0, max(280.0, ui.viewport_w - 32.0));
    let stage_h: f32 = if ui.viewport_w < 460.0 { 360.0 } else { 440.0 };

    kui_ui::div(ui)
        .relative()
        .w(stage_w).max_w(554.0).h(stage_h)
        .rounded(r)
        .overflow_hidden()
        .child(
            kui_ui::div(ui).absolute().inset_0()
                .child(render_pool_house_backdrop(ui, stage_w, stage_h))
        )
        .child(
            kui_ui::div(ui)
                .relative().size_full().p(16.0)
                .flex_col().justify_between().items_start()
                .child(menu_el)
                .child(
                    kui_ui::text_el(ui, note_txt)
                        .text_size(13.0).font_medium().text_color(kgpui::white()).whitespace_nowrap()
                )
        )
}
