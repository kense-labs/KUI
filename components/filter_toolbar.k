// FilterToolbar — Add, replace, or remove one filter per facet with
// floating two-level facet/value menu popover, animated chip width, and Clear all action.
// Pure-K port of KUI registry/src/components/filter_toolbar.rs + family_story/navigation.rs.

namespace kui_filter_toolbar;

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

struct Facet {
    name: u8[..64] = [],
    values: (u8[..64])[..12] = [],
}

struct FiltersChanged {
    active_count: i64 = 0,
    fired: bool = false,
}

struct FilterToolbar {
    id_str: const u8[:] = "filter-toolbar",
    facets: Facet[..12] = [],
    active: i64[..12] = [],
    last_values: i64[..12] = [],
    chips: kui_ui::Slide[..12] = [],
    menu: bool = false,
    facet: i64 = -1,
    popup: kui_ui::Slide = kui_ui::Slide {},
    pane: kui_ui::Slide = kui_ui::Slide {},
    changed: bool = false,
}

fn copy64(s: const u8[:]) -> u8[..64] {
    var out: u8[..64] = [];
    let lim = min(s.len, 64);
    if lim > 0 { out.append(s[0..lim]); }
    out
}

fn facet_new(name: const u8[:], values: const (const u8[:])[:]) -> Facet {
    var vals: (u8[..64])[..12] = [];
    var i: i64 = 0;
    let lim = min(values.len, 12);
    while i < lim {
        vals.push(copy64(values[i]));
        i += 1;
    }
    Facet { name: copy64(name), values: vals }
}

fn new_with_facets(
    id: const u8[:],
    facets_in: const Facet[:],
    init_facets: const i64[:],
    init_values: const i64[:],
) -> FilterToolbar {
    var ft = FilterToolbar {
        id_str: id,
        popup: kui_ui::slide_new(0.0),
        pane: kui_ui::slide_new(1.0),
        ..
    };
    let n = min(facets_in.len, 12);
    var i: i64 = 0;
    while i < n {
        ft.facets.push(facets_in[i]);
        ft.active.push(-1);
        ft.last_values.push(-1);
        ft.chips.push(kui_ui::slide_new(0.0));
        i += 1;
    }
    let m = min(init_facets.len, init_values.len);
    var j: i64 = 0;
    while j < m {
        let f = init_facets[j];
        let v = init_values[j];
        if f >= 0 && f < ft.facets.len && v >= 0 && v < ft.facets[f].values.len {
            ft.active[f] = v;
            ft.last_values[f] = v;
            ft.chips[f].reset(1.0);
        }
        j += 1;
    }
    ft
}

fn demo_facets(ui: const kui_ui::Ui&) -> Facet[..12] {
    var out: Facet[..12] = [];
    let s_vals: (const u8[:])[3] = [
        kui::tr(ui, "In review", "审核中"),
        kui::tr(ui, "On track", "进度正常"),
        kui::tr(ui, "Done", "已完成"),
    ];
    let o_vals: (const u8[:])[3] = ["Emma Collins", "Marcus Johnson", "Ari Singh"];
    let p_vals: (const u8[:])[3] = [
        kui::tr(ui, "High", "高"),
        kui::tr(ui, "Medium", "中"),
        kui::tr(ui, "Low", "低"),
    ];
    out.push(facet_new(kui::tr(ui, "Status", "状态"), s_vals));
    out.push(facet_new(kui::tr(ui, "Owner", "负责人"), o_vals));
    out.push(facet_new(kui::tr(ui, "Priority", "优先级"), p_vals));
    out
}

fn new(id: const u8[:] = "filter-toolbar") -> FilterToolbar {
    var fs: Facet[..12] = [];
    let s_vals: (const u8[:])[3] = ["In review", "On track", "Done"];
    let o_vals: (const u8[:])[3] = ["Emma Collins", "Marcus Johnson", "Ari Singh"];
    let p_vals: (const u8[:])[3] = ["High", "Medium", "Low"];
    fs.push(facet_new("Status", s_vals));
    fs.push(facet_new("Owner", o_vals));
    fs.push(facet_new("Priority", p_vals));
    let init_f: i64[2] = [0, 1];
    let init_v: i64[2] = [0, 0];
    new_with_facets(id, fs[..], init_f, init_v)
}

fn active_count(ft: const FilterToolbar&) -> i64 {
    var c: i64 = 0;
    var i: i64 = 0;
    while i < ft.active.len {
        if ft.active[i] >= 0 { c += 1; }
        i += 1;
    }
    c
}

fn active_value(ft: const FilterToolbar&, f: i64) -> i64 {
    if f < 0 || f >= ft.active.len { return -1; }
    ft.active[f]
}

fn set_filter(ft: FilterToolbar&, f: i64, v: i64) {
    if f < 0 || f >= ft.facets.len { return; }
    if v >= 0 {
        if v >= ft.facets[f].values.len { return; }
        ft.active[f] = v;
        ft.last_values[f] = v;
    } else {
        ft.active[f] = -1;
    }
    ft.menu = false;
    ft.facet = -1;
    ft.changed = true;
}

fn render(ft: FilterToolbar&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let still = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(ft.id_str);
    let add_id = kui_ui::eid_child(base, "add");
    let clear_id = kui_ui::eid_child(base, "clear");
    let back_id = kui_ui::eid_child(base, "back-filter");
    let menu_id = kui_ui::eid_child(base, "filter-menu");
    let origin_id = kui_ui::eid_child(base, "filter-origin");
    let kb_act = ui.click_from_keyboard;
    ft.changed = false;

    let root_b = ui.bounds_of(base);
    let add_b = ui.bounds_of(add_id);
    let menu_b = ui.bounds_of(menu_id);

    // Chip edit & remove handlers
    var fi: i64 = 0;
    while fi < ft.facets.len {
        let edit_id = kui_ui::eid_index(kui_ui::eid_child(base, "edit"), fi);
        let rem_id = kui_ui::eid_index(kui_ui::eid_child(base, "remove"), fi);
        if ui.was_clicked(edit_id) {
            ft.facet = fi;
            ft.menu = true;
            ui.set_focus(menu_id, kb_act);
        }
        if ui.was_clicked(rem_id) {
            set_filter(ft, fi, -1);
        }
        fi += 1;
    }

    if ui.was_clicked(add_id) {
        ft.menu = !ft.menu;
        ft.facet = -1;
        if ft.menu {
            ui.set_focus(menu_id, kb_act);
        }
    }
    if ui.was_clicked(clear_id) {
        var ci: i64 = 0;
        while ci < ft.active.len {
            ft.active[ci] = -1;
            ci += 1;
        }
        ft.menu = false;
        ft.facet = -1;
        ft.changed = true;
    }

    if ft.menu {
        if ui.key_pressed_named("Escape") {
            ft.menu = false;
            ft.facet = -1;
            ui.set_focus(add_id, true);
        } else if ui.was_clicked(back_id) {
            if ft.facet >= 0 {
                ft.facet = -1;
                ft.pane.reset(0.0);
                ft.pane.duration(1.0, 0.16, still);
            } else {
                ft.menu = false;
                ui.set_focus(add_id, kb_act);
            }
        } else if ft.facet < 0 {
            var k: i64 = 0;
            while k < ft.facets.len {
                let fid = kui_ui::eid_index(kui_ui::eid_child(base, "facet"), k);
                if ui.was_clicked(fid) {
                    ft.pane.reset(0.0);
                    ft.pane.duration(1.0, 0.18, still);
                    ft.facet = k;
                    break;
                }
                k += 1;
            }
        } else {
            let f = ft.facet;
            var vi: i64 = 0;
            while vi < ft.facets[f].values.len {
                let vid = kui_ui::eid_index(kui_ui::eid_child(base, "val"), f * 16 + vi);
                if ui.was_clicked(vid) {
                    set_filter(ft, f, vi);
                    ui.set_focus(add_id, kb_act);
                    break;
                }
                vi += 1;
            }
        }
        if ft.menu && menu_b.size.width > 1.0 && ui.mouse_down_outside2(add_b, menu_b) {
            ft.menu = false;
            ft.facet = -1;
        }
    }

    // Build active filter chips row
    var line = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center();

    var act_cnt: i64 = 0;
    var anim_active = false;
    var cf: i64 = 0;
    while cf < ft.facets.len {
        let live = ft.active[cf];
        if live >= 0 {
            ft.last_values[cf] = live;
            act_cnt += 1;
        }
        ft.chips[cf].duration(if live >= 0 { 1.0 } else { 0.0 }, 0.24, still);
        let frac_raw, c_act = ft.chips[cf].value(still);
        if c_act { anim_active = true; }
        let frac = kui_ui::clamp01(frac_raw);
        let v = ft.last_values[cf];
        if v < 0 || v >= ft.facets[cf].values.len || (live < 0 && frac < 0.001) {
            cf += 1;
            continue;
        }

        let fname = ft.facets[cf].name[..];
        let vname = ft.facets[cf].values[v][..];
        let chip_txt = str(fname, " · ", vname);
        let chip_w = kui::label_advance(chip_txt[..], 13.0) + 47.0;
        let edit_id = kui_ui::eid_index(kui_ui::eid_child(base, "edit"), cf);
        let rem_id = kui_ui::eid_index(kui_ui::eid_child(base, "remove"), cf);
        let rem_lbl = kui::tr(ui, "Remove filter", "移除筛选");

        line = line.child(
            kui_ui::div(ui)
                .w((chip_w + 8.0) * frac)
                .flex_none()
                .overflow_hidden()
                .opacity(frac)
                .child(
                    kui_ui::div(ui)
                        .w(chip_w)
                        .flex_none()
                        .rounded(r)
                        .bg(p.stage)
                        .flex_row()
                        .items_center()
                        .child(
                            kui_ui::div(ui)
                                .id_u64(edit_id)
                                .role(kgpui::Role.Button)
                                .aria_label(chip_txt[..])
                                .tab_index(0)
                                .h(34.0)
                                .px_pad(10.0)
                                .rounded(r)
                                .flex_row()
                                .items_center()
                                .justify_center()
                                .gap(6.0)
                                .cursor_pointer()
                                .hover_bg(p.hover)
                                .active_bg(p.line)
                                .focus_ring(p.focus)
                                .child(
                                    kui_ui::text_el(ui, chip_txt[..])
                                        .text_size(13.0)
                                        .text_color(p.ink)
                                        .whitespace_nowrap()
                                )
                        )
                        .child(
                            kui_ui::div(ui)
                                .id_u64(rem_id)
                                .role(kgpui::Role.Button)
                                .aria_label(rem_lbl)
                                .tab_index(0)
                                .size(25.0)
                                .flex_none()
                                .rounded(r)
                                .flex_row()
                                .items_center()
                                .justify_center()
                                .cursor_pointer()
                                .hover_bg(p.hover)
                                .active_bg(p.line)
                                .focus_ring(p.focus)
                                .child(kui::glyph_icon(ui, kui::Glyph.Close, 12.0, p.secondary))
                        )
                )
        );
        cf += 1;
    }

    let add_lbl = kui::tr(ui, "Add filter", "添加筛选");
    let clear_lbl = kui::tr(ui, "Clear all", "清除全部");

    line = line.child(
        kui_ui::div(ui)
            .id_u64(add_id)
            .role(kgpui::Role.Button)
            .aria_label(add_lbl)
            .expanded(ft.menu)
            .tab_index(0)
            .flex_none()
            .h(34.0)
            .px_pad(10.0)
            .rounded(r)
            .border_1()
            .border_color(p.line)
            .flex_row()
            .items_center()
            .justify_center()
            .gap(6.0)
            .cursor_pointer()
            .hover_bg(p.hover)
            .active_bg(p.line)
            .focus_ring(p.focus)
            .child(kui::glyph_icon(ui, kui::Glyph.Plus, 14.0, p.secondary))
            .child(
                kui_ui::text_el(ui, add_lbl)
                    .text_size(13.0)
                    .text_color(p.ink)
                    .whitespace_nowrap()
            )
    );

    if act_cnt > 0 {
        line = line.child(
            kui_ui::div(ui)
                .id_u64(clear_id)
                .role(kgpui::Role.Button)
                .aria_label(clear_lbl)
                .tab_index(0)
                .flex_none()
                .h(34.0)
                .px_pad(10.0)
                .ml(8.0)
                .rounded(r)
                .flex_row()
                .items_center()
                .justify_center()
                .gap(6.0)
                .cursor_pointer()
                .hover_bg(p.hover)
                .active_bg(p.line)
                .focus_ring(p.focus)
                .child(
                    kui_ui::text_el(ui, clear_lbl)
                        .text_size(13.0)
                        .text_color(p.ink)
                        .whitespace_nowrap()
                )
        );
    }

    let fit_w: f32 = max(1.0, min(520.0, ui.viewport_w - 24.0));
    let bar_panel = kui_ui::div(ui)
        .w(fit_w)
        .p(12.0)
        .rounded(r)
        .bg(p.panel)
        .text_color(p.ink)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .flex_col()
        .child(line);

    var root = kui_ui::div(ui)
        .id_u64(base)
        .relative()
        .w(fit_w)
        .flex_col()
        .child(bar_panel);

    ft.popup.duration(if ft.menu { 1.0 } else { 0.0 }, 0.22, still);
    let pop_raw, pop_act = ft.popup.value(still);
    if pop_act { anim_active = true; }
    let a = kui_ui::clamp01(pop_raw);

    let pane_val, pane_act = ft.pane.value(still);
    if pane_act { anim_active = true; }
    if anim_active { ui.request_animation_frame(); }

    if ft.menu || a > 0.001 {
        let vw = ui.viewport_w;
        let vh = ui.viewport_h;
        let menu_w = max(1.0, min(238.0, vw - 24.0));
        let total: i64 = if ft.facet >= 0 && ft.facet < ft.facets.len {
            ft.facets[ft.facet].values.len
        } else {
            ft.facets.len
        };
        let max_h = max(40.0, vh - 20.0);
        let natural_h = min(46.0 + 34.0 * total, max_h);

        let right = add_b.origin.x + add_b.size.width * 0.5 > vw * 0.5;
        let up = add_b.origin.y + natural_h > vh - 8.0 && add_b.bottom() > natural_h;

        let has_ab = add_b.size.width > 0.0 || add_b.size.height > 0.0;
        let shell_w = if has_ab { add_b.size.width + (menu_w - add_b.size.width) * a } else { menu_w };
        let shell_h = if has_ab { add_b.size.height + (natural_h - add_b.size.height) * a } else { natural_h };

        let head_lbl: const u8[:] = if ft.facet >= 0 && ft.facet < ft.facets.len {
            ft.facets[ft.facet].name[..]
        } else {
            add_lbl
        };

        var menu = kui_ui::div(ui)
            .w(menu_w)
            .flex_none()
            .max_h(max_h)
            .overflow_y_scroll()
            .p(5.0)
            .relative()
            .left(12.0 * (1.0 - pane_val))
            .opacity(kui_ui::clamp01((a - 0.2) / 0.8))
            .flex_col()
            .child(
                kui_ui::div(ui)
                    .id_u64(back_id)
                    .role(kgpui::Role.Button)
                    .aria_label(add_lbl)
                    .tab_index(0)
                    .w_full()
                    .h(34.0)
                    .px_pad(10.0)
                    .rounded(r)
                    .flex_row()
                    .items_center()
                    .justify_start()
                    .gap(6.0)
                    .cursor_pointer()
                    .hover_bg(p.hover)
                    .active_bg(p.line)
                    .focus_ring(p.focus)
                    .child(
                        kui_ui::text_el(ui, head_lbl)
                            .text_size(13.0)
                            .text_color(p.ink)
                            .whitespace_nowrap()
                    )
            );

        if ft.facet >= 0 && ft.facet < ft.facets.len {
            let f = ft.facet;
            var vi: i64 = 0;
            while vi < ft.facets[f].values.len {
                let vid = kui_ui::eid_index(kui_ui::eid_child(base, "val"), f * 16 + vi);
                let vnm = ft.facets[f].values[vi][..];
                menu = menu.child(
                    kui_ui::div(ui)
                        .id_u64(vid)
                        .role(kgpui::Role.Button)
                        .aria_label(vnm)
                        .tab_index(0)
                        .w_full()
                        .h(34.0)
                        .px_pad(10.0)
                        .rounded(r)
                        .flex_row()
                        .items_center()
                        .justify_start()
                        .gap(6.0)
                        .cursor_pointer()
                        .hover_bg(p.hover)
                        .active_bg(p.line)
                        .focus_ring(p.focus)
                        .child(
                            kui_ui::text_el(ui, vnm)
                                .text_size(13.0)
                                .text_color(p.ink)
                                .whitespace_nowrap()
                        )
                );
                vi += 1;
            }
        } else {
            var k: i64 = 0;
            while k < ft.facets.len {
                let fid = kui_ui::eid_index(kui_ui::eid_child(base, "facet"), k);
                let fnm = ft.facets[k].name[..];
                menu = menu.child(
                    kui_ui::div(ui)
                        .id_u64(fid)
                        .role(kgpui::Role.Button)
                        .aria_label(fnm)
                        .tab_index(0)
                        .w_full()
                        .h(34.0)
                        .px_pad(10.0)
                        .rounded(r)
                        .flex_row()
                        .items_center()
                        .justify_between()
                        .gap(6.0)
                        .cursor_pointer()
                        .hover_bg(p.hover)
                        .active_bg(p.line)
                        .focus_ring(p.focus)
                        .child(
                            kui_ui::text_el(ui, fnm)
                                .text_size(13.0)
                                .text_color(p.ink)
                                .whitespace_nowrap()
                        )
                        .child(kui::glyph_icon(ui, kui::Glyph.Arrow, 12.0, p.faint))
                );
                k += 1;
            }
        }

        var ox: f32 = 0.0;
        var oy: f32 = 0.0;
        let ost = ui.states.get(origin_id);
        if ost != null {
            ox = ost.bounds.origin.x;
            oy = ost.bounds.origin.y;
        } else if root_b.size.width > 0.0 || root_b.size.height > 0.0 {
            ox = root_b.origin.x;
            oy = root_b.origin.y;
        }

        let raw_x = if right { add_b.right() - shell_w } else { add_b.origin.x };
        let raw_y = if up { add_b.bottom() - shell_h } else { add_b.origin.y };
        let pos_x = min(max(8.0, raw_x), max(8.0, vw - 8.0 - shell_w));
        let pos_y = min(max(8.0, raw_y), max(8.0, vh - 8.0 - shell_h));

        let shell = kui_ui::div(ui)
            .id_u64(menu_id)
            .role(kgpui::Role.Group)
            .tab_index(-1)
            .overlay()
            .absolute()
            .left(pos_x - ox)
            .top(pos_y - oy)
            .w(shell_w)
            .h(shell_h)
            .rounded(r)
            .bg(p.panel)
            .text_color(p.ink)
            .border_1()
            .border_color(p.line)
            .overflow_hidden()
            .shadow_lg()
            .flex_col()
            .child(menu);
        ui.nodes[shell.idx].style.stop_propagation = true;

        let origin_wrap = kui_ui::div(ui)
            .id_u64(origin_id)
            .absolute()
            .left(0.0)
            .top(0.0)
            .size(0.0)
            .child(shell);

        root = root.child(origin_wrap);
    }

    root
}

fn render_with_event(ft: FilterToolbar&, ui: kui_ui::Ui&) -> kui_ui::El, FiltersChanged {
    let el = render(ft, ui);
    return el, FiltersChanged { active_count: active_count(ft), fired: ft.changed };
}

var g_ft: FilterToolbar = FilterToolbar {};

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let fs = demo_facets(ui);
    if ui.begin_demo("demo:filter-toolbar", true) {
        let init_f: i64[2] = [0, 1];
        let init_v: i64[2] = [0, 0];
        g_ft = new_with_facets("demo-filter-toolbar", fs[..], init_f, init_v);
    } else if g_ft.facets.len == fs.len {
        var i: i64 = 0;
        while i < fs.len {
            g_ft.facets[i] = fs[i];
            i += 1;
        }
    }
    render(g_ft, ui)
}
