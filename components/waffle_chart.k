// WaffleChart — 10x10 proportional unit-grid waffle chart with animated cells, segmented tabs, cursor ring, tooltip, and interactive legend.
// Source-to-source pure-K port of KUI registry/src/components/waffle_chart.rs & extra_story/charts.rs.

namespace kui_waffle_chart;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.text;
import engine.draw;
import engine.path;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;
import primitives.color_motion;
import components.animated_counter;

struct WaffleCategory {
    id: const u8[:],
    label: const u8[:],
    value: f64,
    has_color: bool = false,
    color: kgpui::Hsla = kgpui::Hsla { .. },
}

fn category_new(id: const u8[:], label: const u8[:], value: f64) -> WaffleCategory {
    WaffleCategory {
        id: id,
        label: label,
        value: if is_finite(value) && value > 0.0 { value } else { 0.0 },
        has_color: false,
        color: kgpui::Hsla { .. },
    }
}

fn with_color(c: WaffleCategory, color: kgpui::Hsla) -> WaffleCategory {
    WaffleCategory { has_color: true, color: color, ..c }
}

struct WaffleInspect {
    id: const u8[:] = "",
    value: f64 = 0.0,
    share: f64 = 0.0,
}

struct WaffleTabChange {
    index: i64 = 0,
}

struct WaffleChart {
    id_str: const u8[:],
    label: const u8[:] = "",
    title: const u8[:] = "",
    subtitle: const u8[:] = "",
    unit: const u8[:] = "",
    tab: i64 = 0,
    pinned: i64 = -1,
    active_slot: i64 = -1,
    pointer_slot: i64 = -1,
    key_cursor: bool = false,
    visible: bool = true,
    hidden_hashes: u64[..16] = [],
    has_inspect: bool = false,
    last_inspect: WaffleInspect = WaffleInspect {},
    tab_changed: bool = false,
    last_tab_change: WaffleTabChange = WaffleTabChange {},
}

fn new(id: const u8[:], title: const u8[:], subtitle: const u8[:], unit: const u8[:]) -> WaffleChart {
    WaffleChart {
        id_str: id,
        label: title,
        title: title,
        subtitle: subtitle,
        unit: unit,
        tab: 0,
        pinned: -1,
        active_slot: -1,
        pointer_slot: -1,
        key_cursor: false,
        visible: true,
        hidden_hashes: [],
        has_inspect: false,
        last_inspect: WaffleInspect {},
        tab_changed: false,
        last_tab_change: WaffleTabChange {},
    }
}

fn with_header(w: WaffleChart, title: const u8[:], subtitle: const u8[:]) -> WaffleChart {
    WaffleChart { title: title, subtitle: subtitle, ..w }
}

fn set_subtitle(w: WaffleChart&, subtitle: const u8[:]) {
    w.subtitle = subtitle;
}

fn with_unit(w: WaffleChart, unit: const u8[:]) -> WaffleChart {
    WaffleChart { unit: unit, ..w }
}

fn set_label(w: WaffleChart&, label: const u8[:]) {
    w.label = label;
}

fn set_tab(w: WaffleChart&, index: i64) {
    w.tab = max(0, index);
}

fn set_visible(w: WaffleChart&, visible: bool) {
    w.visible = visible;
}

fn is_hidden(w: const WaffleChart&, cat_id: const u8[:]) -> bool {
    let h = kui_ui::eid_hash(cat_id);
    var i: i64 = 0;
    while i < w.hidden_hashes.len {
        if w.hidden_hashes[i] == h { return true; }
        i += 1;
    }
    false
}

fn set_hidden(w: WaffleChart&, cat_id: const u8[:], hide: bool) {
    let h = kui_ui::eid_hash(cat_id);
    var found: i64 = -1;
    var i: i64 = 0;
    while i < w.hidden_hashes.len {
        if w.hidden_hashes[i] == h { found = i; break; }
        i += 1;
    }
    if hide && found < 0 && w.hidden_hashes.len < 16 {
        w.hidden_hashes.push(h);
    } else if !hide && found >= 0 {
        var next: u64[..16] = [];
        var j: i64 = 0;
        while j < w.hidden_hashes.len {
            if j != found { next.push(w.hidden_hashes[j]); }
            j += 1;
        }
        w.hidden_hashes = next;
    }
}

fn category_color(cat_idx: i64, item: WaffleCategory, p: kui::Paint) -> kgpui::Hsla {
    if item.has_color { return item.color; }
    if cat_idx == 0 { return kui_ui::rgb(0x55adff); }
    if cat_idx == 1 { return kui_ui::rgb(0x9c37be); }
    if cat_idx == 2 { return kui_ui::rgb(0xe66e00); }
    if cat_idx == 3 { return kui_ui::rgb(0x00a861); }
    if cat_idx == 4 { return kui::oklab_mix(p.panel, p.ink, 0.40); }
    if cat_idx == 5 { return kui::oklab_mix(p.panel, p.ink, 0.20); }
    kui::oklab_mix(p.panel, p.ink, 0.10)
}

fn format_thousands(value: f64) -> u8[>..] {
    var out: u8[>..] = [];
    let rounded = round(if is_finite(value) { value } else { 0.0 }) as i64;
    if rounded < 0 { out.push('-'); }
    let mag: i64 = if rounded < 0 { -rounded } else { rounded };
    let digits = str(mag);
    var i: i64 = 0;
    while i < digits.len {
        if i > 0 && ((digits.len - i) % 3) == 0 { out.push(','); }
        out.push(digits[i]);
        i += 1;
    }
    out
}

// Cumulative boundary rounding so categories always tile 100 cells exactly
// (DE: 43/4/1/15/26/11, FR: 14/12/65/6/1/2, UK: 34/2/14/35/1/14, US: 14/6/19/43/16/2).
fn compute_counts_filtered(cats: const WaffleCategory[:], hidden: const u64[:]) -> i64[>..] {
    var out: i64[>..] = [];
    var vals: f64[>..] = [];
    var total: f64 = 0.0;
    var i: i64 = 0;
    while i < cats.len {
        let ch = kui_ui::eid_hash(cats[i].id);
        var is_h = false;
        var hi: i64 = 0;
        while hi < hidden.len {
            if hidden[hi] == ch { is_h = true; break; }
            hi += 1;
        }
        let v: f64 = if !is_h && is_finite(cats[i].value) && cats[i].value > 0.0 { cats[i].value } else { 0.0 };
        vals.push(v);
        total += v;
        i += 1;
    }
    if !is_finite(total) || total <= 0.0 {
        var z: i64 = 0;
        while z < cats.len {
            out.push(0);
            z += 1;
        }
        return out;
    }
    var boundary: i64 = 0;
    var cum: f64 = 0.0;
    var si: i64 = 0;
    while si < vals.len {
        cum += (vals[si] / total) * 100.0;
        let next = max(0, min(100, round(cum) as i64));
        let cnt = max(0, next - boundary);
        out.push(cnt);
        boundary = next;
        si += 1;
    }
    out
}

fn compute_counts(cats: const WaffleCategory[:]) -> i64[>..] {
    var empty: u64[..1] = [];
    compute_counts_filtered(cats, empty)
}

fn intersects_viewport(b: kui_ui::Bounds, vp_w: f32, vp_h: f32) -> bool {
    b.size.width > 0.0
        && b.size.height > 0.0
        && b.origin.x < vp_w
        && b.origin.y < vp_h
        && b.origin.x + b.size.width > 0.0
        && b.origin.y + b.size.height > 0.0
}

fn find_first_slot_for_cat(assignment: const i64[:], cat_i: i64) -> i64 {
    var s: i64 = 0;
    while s < assignment.len {
        if assignment[s] == cat_i { return s; }
        s += 1;
    }
    -1
}

fn render_waffle(
    w: WaffleChart&,
    ui: kui_ui::Ui&,
    cats: const WaffleCategory[:],
    tabs: const (const u8[:])[:],
) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let base = kui_ui::eid_hash(w.id_str);
    let grid_id = kui_ui::eid_child(base, "grid");
    let anim_meta_id = kui_ui::eid_child(base, "anim-meta");
    let cell_base = kui_ui::eid_child(base, "cell");

    w.tab_changed = false;
    var ti: i64 = 0;
    while ti < tabs.len {
        let tid = kui_ui::eid_index(kui_ui::eid_child(base, "tab"), ti);
        let key_act = ui.is_focused(tid)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
        if ui.was_clicked(tid) || (key_act && !ui.was_clicked_keyboard(tid)) {
            if w.tab != ti {
                w.tab = ti;
                w.pinned = -1;
                w.pointer_slot = -1;
                w.active_slot = -1;
                w.key_cursor = false;
                w.tab_changed = true;
                w.last_tab_change = WaffleTabChange { index: ti };
            }
        }
        ti += 1;
    }

    var preview_cat: i64 = -1;
    var li: i64 = 0;
    while li < cats.len {
        let lid = kui_ui::eid_index(kui_ui::eid_child(base, "leg"), li);
        if ui.is_hovered(lid) { preview_cat = li; }
        let key_act = ui.is_focused(lid)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
        if ui.was_clicked(lid) || (key_act && !ui.was_clicked_keyboard(lid)) {
            w.pinned = if w.pinned == li { -1 } else { li };
        }
        li += 1;
    }

    let counts = compute_counts_filtered(cats, w.hidden_hashes);
    var cat_colors: kgpui::Hsla[>..] = [];
    var ci_c: i64 = 0;
    while ci_c < cats.len {
        cat_colors.push(category_color(ci_c, cats[ci_c], p));
        ci_c += 1;
    }
    var assignment: i64[>..] = [];
    var ci_a: i64 = 0;
    while ci_a < counts.len {
        var rep: i64 = 0;
        while rep < counts[ci_a] {
            assignment.push(ci_a);
            rep += 1;
        }
        ci_a += 1;
    }

    // Reconcile 100 animated cells with category-preserving reuse & bottom-left wave stagger.
    var sig: i64 = assignment.len * 131 + (if dark { 7 } else { 3 });
    var si_s: i64 = 0;
    while si_s < counts.len {
        sig = sig * 31 + counts[si_s] + si_s * 17;
        si_s += 1;
    }
    var need_reconcile = false;
    var first_init = false;
    {
        let am .= ui.state_of(anim_meta_id);
        if !am.initialized {
            am.initialized = true;
            am.int_val = sig;
            need_reconcile = true;
            first_init = true;
        } else if am.int_val != sig {
            am.int_val = sig;
            need_reconcile = true;
        }
    }

    if need_reconcile {
        // Snapshot existing cells for category-preserving reuse.
        var prev_cat: i64[..100] = [];
        var prev_x: f32[..100] = [];
        var prev_y: f32[..100] = [];
        var prev_used: bool[..100] = [];
        if !first_init {
            var pi: i64 = 0;
            while pi < 100 {
                let cs .= ui.state_of(kui_ui::eid_index(cell_base, pi));
                if cs.initialized {
                    let xv, _ = cs.primary_slide.value(rm);
                    let yv, _ = cs.secondary_slide.value(rm);
                    prev_cat.push(cs.int_val);
                    prev_x.push(xv);
                    prev_y.push(yv);
                    prev_used.push(false);
                }
                pi += 1;
            }
        }
        var reserved: i64[..100] = [];
        var slot_r: i64 = 0;
        while slot_r < assignment.len && slot_r < 100 {
            let want_cat = assignment[slot_r];
            var found_p: i64 = -1;
            var pi: i64 = 0;
            while pi < prev_cat.len {
                if !prev_used[pi] && prev_cat[pi] == want_cat {
                    prev_used[pi] = true;
                    found_p = pi;
                    break;
                }
                pi += 1;
            }
            reserved.push(found_p);
            slot_r += 1;
        }
        var slot_u: i64 = 0;
        while slot_u < assignment.len && slot_u < 100 {
            let cat_idx = assignment[slot_u];
            var from_p = reserved[slot_u];
            if from_p < 0 {
                var pi: i64 = 0;
                while pi < prev_cat.len {
                    if !prev_used[pi] {
                        prev_used[pi] = true;
                        from_p = pi;
                        break;
                    }
                    pi += 1;
                }
            }
            let tx = (slot_u / 10) as f32;
            let ty = (9 - (slot_u % 10)) as f32;
            let delay = (slot_u as f32) / 100.0 * 0.32;
            let cs .= ui.state_of(kui_ui::eid_index(cell_base, slot_u));
            cs.initialized = true;
            if first_init || from_p < 0 {
                cs.int_val = cat_idx;
                cs.float_val = cat_idx;
                cs.primary_slide.reset(tx);
                cs.secondary_slide.reset(ty);
                cs.hover_slide.reset(0.0);
                cs.hover_slide.delayed(1.0, 0.24, delay, rm);
                cs.press_slide.reset(1.0);
                cs.bg_hover_slide.reset(1.0);
            } else {
                let old_cat = prev_cat[from_p];
                let old_x = prev_x[from_p];
                let old_y = prev_y[from_p];
                let moving_cell = (old_cat != cat_idx) || (abs(old_x - tx) > 0.001) || (abs(old_y - ty) > 0.001);
                cs.float_val = old_cat;
                cs.int_val = cat_idx;
                cs.primary_slide.reset(old_x);
                cs.secondary_slide.reset(old_y);
                cs.primary_slide.duration(tx, 0.48, rm);
                cs.secondary_slide.duration(ty, 0.48, rm);
                cs.hover_slide.duration(1.0, 0.24, rm);
                if old_cat != cat_idx {
                    cs.bg_hover_slide.reset(0.0);
                    cs.bg_hover_slide.delayed(1.0, 0.48, delay, rm);
                } else {
                    cs.bg_hover_slide.reset(1.0);
                }
                if moving_cell {
                    cs.press_slide.reset(0.0);
                    cs.press_slide.duration(1.0, 0.50, rm);
                } else {
                    cs.press_slide.reset(1.0);
                }
            }
            slot_u += 1;
        }
    }

    let board: f32 = 232.0;
    let cell: f32 = 20.5;
    let pitch: f32 = 23.5;

    // Grid keyboard navigation (Right/Left/Up/Down/Home/End/PageUp/PageDown/Escape).
    let n_cells = assignment.len;
    if ui.is_focused(grid_id) && n_cells > 0 {
        let cur_at = max(0, min(n_cells - 1, if w.pointer_slot >= 0 { w.pointer_slot } else if w.active_slot >= 0 { w.active_slot } else { 0 }));
        let col = cur_at / 10;
        let within = cur_at % 10;
        let cur_cat = assignment[cur_at];
        var handled = false;
        var next_slot: i64 = cur_at;
        if ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight") {
            let cand = min(9, col + 1) * 10 + within;
            if cand < n_cells { next_slot = cand; }
            handled = true;
        } else if ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft") {
            next_slot = max(0, col - 1) * 10 + within;
            handled = true;
        } else if ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp") {
            let cand = col * 10 + min(9, within + 1);
            if cand < n_cells { next_slot = cand; }
            handled = true;
        } else if ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown") {
            next_slot = col * 10 + max(0, within - 1);
            handled = true;
        } else if ui.key_pressed_named("Home") {
            next_slot = 0;
            handled = true;
        } else if ui.key_pressed_named("End") {
            next_slot = n_cells - 1;
            handled = true;
        } else if ui.key_pressed_named("PageUp") {
            var c_scan = cur_cat - 1;
            next_slot = -1;
            while c_scan >= 0 {
                let f = find_first_slot_for_cat(assignment, c_scan);
                if f >= 0 { next_slot = f; break; }
                c_scan -= 1;
            }
            if next_slot < 0 { next_slot = cur_at; }
            handled = true;
        } else if ui.key_pressed_named("PageDown") {
            var c_scan = cur_cat + 1;
            next_slot = -1;
            while c_scan < cats.len {
                let f = find_first_slot_for_cat(assignment, c_scan);
                if f >= 0 { next_slot = f; break; }
                c_scan += 1;
            }
            if next_slot < 0 { next_slot = cur_at; }
            handled = true;
        } else if ui.key_pressed_named("Escape") {
            next_slot = -1;
            w.pinned = -1;
            handled = true;
        }
        if handled {
            w.pointer_slot = next_slot;
            w.key_cursor = next_slot >= 0;
        }
    }

    // Pointer hover inspection over grid cells (does NOT pin on click, matching Rust).
    let gb = ui.bounds_of(grid_id);
    if gb.size.width > 10.0 && gb.size.height > 10.0 {
        if ui.is_hovered(grid_id) && ui.has_mouse_move() {
            let lx = ui.mouse_pos.x - gb.origin.x;
            let ly = ui.mouse_pos.y - gb.origin.y;
            let col = floor(lx / pitch) as i64;
            let row = floor(ly / pitch) as i64;
            var hit: i64 = -1;
            if lx >= 0.0 && ly >= 0.0 && col >= 0 && col < 10 && row >= 0 && row < 10 {
                let in_cell_x = lx < (col) * pitch + cell;
                let in_cell_y = ly < (row) * pitch + cell;
                if in_cell_x && in_cell_y {
                    let slot = col * 10 + (9 - row);
                    if slot >= 0 && slot < assignment.len { hit = slot; }
                }
            }
            w.pointer_slot = hit;
            w.key_cursor = false;
        } else if ui.is_hovered(grid_id) && !w.key_cursor {
            let lx = ui.mouse_pos.x - gb.origin.x;
            let ly = ui.mouse_pos.y - gb.origin.y;
            let col = floor(lx / pitch) as i64;
            let row = floor(ly / pitch) as i64;
            var hit: i64 = -1;
            if lx >= 0.0 && ly >= 0.0 && col >= 0 && col < 10 && row >= 0 && row < 10 {
                let in_cell_x = lx < (col) * pitch + cell;
                let in_cell_y = ly < (row) * pitch + cell;
                if in_cell_x && in_cell_y {
                    let slot = col * 10 + (9 - row);
                    if slot >= 0 && slot < assignment.len { hit = slot; }
                }
            }
            w.pointer_slot = hit;
        } else if !ui.is_hovered(grid_id) && !w.key_cursor {
            w.pointer_slot = -1;
        }
    }

    // Resolve active slot & focused category
    var active_slot: i64 = w.pointer_slot;
    if active_slot < 0 {
        let target_cat = if preview_cat >= 0 { preview_cat } else { w.pinned };
        if target_cat >= 0 {
            active_slot = find_first_slot_for_cat(assignment, target_cat);
        }
    }
    w.active_slot = active_slot;
    let focus_cat: i64 = if active_slot >= 0 && active_slot < assignment.len {
        assignment[active_slot]
    } else {
        -1
    };

    if focus_cat >= 0 && focus_cat < cats.len {
        var vis_total: f64 = 0.0;
        var vi: i64 = 0;
        while vi < cats.len {
            if !is_hidden(w, cats[vi].id) { vis_total += max(0.0, cats[vi].value); }
            vi += 1;
        }
        let share_f: f64 = if vis_total > 0.0 { cats[focus_cat].value / vis_total } else { 0.0 };
        w.has_inspect = true;
        w.last_inspect = WaffleInspect {
            id: cats[focus_cat].id,
            value: cats[focus_cat].value,
            share: share_f,
        };
    }

    // Sample all animated cells and build GPU vector drawlist.
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    var moving = false;

    var slot_p: i64 = 0;
    while slot_p < assignment.len && slot_p < 100 {
        let ci = assignment[slot_p];
        var sx: f32 = (slot_p / 10);
        var sy: f32 = (9 - (slot_p % 10));
        var alpha: f32 = 1.0;
        var fl: f32 = 1.0;
        var ct: f32 = 1.0;
        var old_ci: i64 = ci;
        {
            let cs .= ui.state_of(kui_ui::eid_index(cell_base, slot_p));
            if cs.initialized {
                let xv, xm = cs.primary_slide.value(rm);
                let yv, ym = cs.secondary_slide.value(rm);
                let av, am = cs.hover_slide.value(rm);
                let fv, fm = cs.press_slide.value(rm);
                let cv, cm = cs.bg_hover_slide.value(rm);
                sx = xv;
                sy = yv;
                alpha = kui_ui::clamp01(av);
                fl = kui_ui::clamp01(fv);
                ct = kui_ui::clamp01(cv);
                old_ci = cs.float_val as i64;
                if xm || ym || am || fm || cm { moving = true; }
            }
        }
        let pop = 0.4 + 0.6 * alpha;
        let dip = 1.0 - 0.38 * sin((PI) * fl);
        let sq_size = cell * pop * dip;
        let ox = sx * pitch + (cell - sq_size) * 0.5;
        let oy = sy * pitch + (cell - sq_size) * 0.5;
        let corner_r = sq_size * 0.22;
        let dim: f32 = if focus_cat < 0 || focus_cat == ci { 1.0 } else { 0.26 };
        let base_col = if old_ci >= 0 && old_ci < cat_colors.len && ct < 0.999 {
            kui::oklab_mix(cat_colors[old_ci], cat_colors[ci], ct)
        } else {
            cat_colors[ci]
        };
        let c_fill = base_col.opacity(alpha * dim);

        if active_slot == slot_p {
            // Reference cursor ring: 3.5px ink@55% outline + 2px surface gap
            pb.reset();
            pb.add_rounded_rect(ox - 3.5, oy - 3.5, sq_size + 7.0, sq_size + 7.0, corner_r + 3.5, corner_r + 3.5);
            pb.fill_into(dl, p.ink.opacity(0.55));
            pb.reset();
            pb.add_rounded_rect(ox - 2.0, oy - 2.0, sq_size + 4.0, sq_size + 4.0, corner_r + 2.0, corner_r + 2.0);
            pb.fill_into(dl, p.panel);
        }

        pb.reset();
        pb.add_rounded_rect(ox, oy, sq_size, sq_size, corner_r, corner_r);
        pb.fill_into(dl, c_fill);
        slot_p += 1;
    }

    let has_bounds = gb.size.width > 0.0 && gb.size.height > 0.0;
    let on_screen = w.visible && (!has_bounds || intersects_viewport(gb, ui.viewport_w, ui.viewport_h));
    if moving && on_screen {
        ui.request_animation_frame();
    }

    let grid_aria_base = if w.label.len > 0 { w.label } else { w.title };
    let grid_aria: u8[>..] = if is_zh {
        str(grid_aria_base, "。共 ", assignment.len, " 个单元。使用方向键移动焦点，使用 Page Up 和 Page Down 在分类之间跳转")
    } else {
        str(grid_aria_base, ". ", assignment.len, " cells. Use the arrow keys to move between cells, Page Up and Page Down to jump between categories")
    };

    var grid_box = kui_ui::div(ui)
        .id_u64(grid_id)
        .role(kgpui::Role.Group)
        .aria_label(grid_aria)
        .tab_index(0)
        .focus_ring(p.focus)
        .relative()
        .flex_none()
        .w(board)
        .h(board)
        .cursor_pointer()
        .child(kui_ui::canvas_el(ui, board, board, dl.vertices));

    // Floating tooltip when inspecting a cell/category
    if active_slot >= 0 && focus_cat >= 0 && focus_cat < cats.len {
        let item = cats[focus_cat];
        let share = counts[focus_cat];
        let col_i = active_slot / 10;
        let cell_row = 9 - (active_slot % 10);
        let center_x = (col_i) * pitch + cell * 0.5;
        let cell_top = (cell_row) * pitch;
        let share_txt = str(share, "%");
        let meta_txt: u8[>..] = if w.unit.len > 0 {
            str(format_thousands(item.value), " ", w.unit)
        } else {
            format_thousands(item.value)
        };
        let name_w = kui_ui::measure_text_width(item.label, 14.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
        let share_w = kui_ui::measure_text_width(share_txt, 14.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
        let meta_w = kui_ui::measure_text_width(meta_txt, 12.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
        let row_w = 12.0 + 10.0 + 8.0 + name_w + 8.0 + share_w + 12.0;
        let tip_w = max(150.0, min(240.0, max(row_w, 18.0 + meta_w + 12.0)));
        let tip_h: f32 = 56.0;
        let tip_left = max(0.0, min(max(0.0, board - tip_w), center_x - tip_w * 0.5));
        let above = cell_top - tip_h - 10.0;
        let tip_top = if above >= 0.0 { above } else { cell_top + cell + 10.0 };
        grid_box = grid_box.child(
            kui_ui::div(ui)
                .absolute()
                .left(tip_left)
                .top(tip_top)
                .w(tip_w)
                .px_pad(12.0)
                .py_pad(8.0)
                .rounded(14.0)
                .bg(p.panel)
                .border_1()
                .border_color(p.line)
                .shadow_lg()
                .flex_col()
                .gap(2.0)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .gap(8.0)
                        .child(kui_ui::div(ui).size(10.0).rounded(3.0).bg(cat_colors[focus_cat]).flex_none())
                        .child(
                            kui_ui::text_el(ui, item.label)
                                .flex_1()
                                .min_w(0.0)
                                .text_size(14.0)
                                .line_height(18.0)
                                .text_color(p.secondary)
                                .truncate(),
                        )
                        .child(
                            kui_ui::text_el(ui, share_txt)
                                .flex_none()
                                .text_size(14.0)
                                .line_height(18.0)
                                .font_medium()
                                .text_color(p.ink)
                                .whitespace_nowrap(),
                        ),
                )
                .child(
                    kui_ui::text_el(ui, meta_txt)
                        .ml(18.0)
                        .text_size(12.0)
                        .line_height(20.0)
                        .text_color(p.faint)
                        .whitespace_nowrap(),
                ),
        );
    }

    // Legend with embedded AnimatedCounter per row
    let counter_base = kui_ui::eid_child(base, "cnt");
    var legend_col = kui_ui::div(ui).flex_1().min_w(160.0).flex_col().gap(2.0);
    var leg_i: i64 = 0;
    while leg_i < cats.len {
        let lid = kui_ui::eid_index(kui_ui::eid_child(base, "leg"), leg_i);
        let on = focus_cat == leg_i;
        let hov = ui.is_hovered(lid);
        let dim = focus_cat >= 0 && !on;
        let swatch = cat_colors[leg_i];
        let leg_aria = str(cats[leg_i].label, ": ", counts[leg_i], "%");

        var cnt = kui_animated_counter::new("waffle-cnt", counts[leg_i])
            .with_suffix("%")
            .with_size(16.0)
            .with_wheel_style(1.2, 0.18, kui_ui::FontWeight.Medium)
            .with_accessibility(false);
        cnt.set_visible(w.visible);
        let cnt_el = kui_animated_counter::render_u64(cnt, ui, kui_ui::eid_index(counter_base, leg_i));

        legend_col = legend_col.child(
            kui_ui::div(ui)
                .id_u64(lid)
                .role(kgpui::Role.Button)
                .aria_label(leg_aria)
                .aria_toggled(if w.pinned == leg_i { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(0)
                .focus_ring(p.focus)
                .w_full()
                .h(36.0)
                .pl(10.0)
                .pr(4.0)
                .rounded(12.0)
                .bg(if on { p.ink.opacity(0.05) } else { kgpui::transparent_black() })
                .opacity(if dim { 0.5 } else { 1.0 })
                .flex_row()
                .items_center()
                .gap(10.0)
                .cursor_pointer()
                .child(kui_ui::div(ui).size(10.0).rounded(3.0).bg(swatch).flex_none())
                .child(
                    kui_ui::text_el(ui, cats[leg_i].label)
                        .flex_1()
                        .min_w(0.0)
                        .text_size(14.0)
                        .line_height(19.6)
                        .text_color(if on || hov { p.ink } else { p.secondary })
                        .truncate(),
                )
                .child(
                    kui_ui::div(ui)
                        .min_w(51.0)
                        .flex_none()
                        .flex_row()
                        .justify_end()
                        .child(cnt_el),
                ),
        );
        leg_i += 1;
    }

    let body = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(24.0)
        .child(grid_box)
        .child(legend_col);

    // Card-less mode when neither title nor tabs are provided
    if w.title.len == 0 && tabs.len == 0 {
        return body;
    }

    let narrow_card = ui.viewport_w < 420.0;
    let card_pad: f32 = if narrow_card { 16.0 } else { 24.0 };

    var top_row = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_start()
        .justify_between()
        .gap(12.0);

    if w.title.len > 0 {
        var heading = kui_ui::div(ui)
            .flex_1()
            .min_w(0.0)
            .flex_col()
            .gap(2.0)
            .child(
                kui_ui::text_el(ui, w.title)
                    .text_size(16.0)
                    .line_height(22.0)
                    .font_medium()
                    .text_color(p.ink)
                    .truncate(),
            );
        if w.subtitle.len > 0 {
            heading = heading.child(
                kui_ui::text_el(ui, w.subtitle)
                    .text_size(14.0)
                    .line_height(20.0)
                    .text_color(p.faint)
                    .truncate(),
            );
        }
        top_row = top_row.child(heading);
    }

    if tabs.len > 0 {
        let track_bg = if dark { p.tray } else { p.stage };
        let active_border = if dark { kgpui::hsla(0.0, 0.0, 1.0, 0.10) } else { p.line.opacity(0.85) };
        var tab_bar = kui_ui::div(ui)
            .role(kgpui::Role.TabList)
            .flex_none()
            .p(3.0)
            .rounded_full()
            .bg(track_bg)
            .border_1()
            .border_color(p.line)
            .flex_row()
            .items_center()
            .gap(2.0);
        var tb_i: i64 = 0;
        while tb_i < tabs.len {
            let tid = kui_ui::eid_index(kui_ui::eid_child(base, "tab"), tb_i);
            let sel = w.tab == tb_i;
            var tab_btn = kui_ui::div(ui)
                .id_u64(tid)
                .role(kgpui::Role.Tab)
                .aria_label(tabs[tb_i])
                .selected(sel)
                .tab_index(0)
                .focus_ring(p.focus)
                .flex_none()
                .h(30.0)
                .px_pad(10.0)
                .rounded_full()
                .bg(if sel { p.panel } else { kgpui::transparent_black() })
                .hover_bg(if sel { p.panel } else { p.hover })
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .child(
                    kui_ui::text_el(ui, tabs[tb_i])
                        .text_size(13.0)
                        .font_medium()
                        .text_color(if sel { p.ink } else { p.secondary })
                        .whitespace_nowrap(),
                );
            if sel {
                tab_btn = tab_btn.border_1().border_color(active_border).shadow_sm();
            }
            tab_bar = tab_bar.child(tab_btn);
            tb_i += 1;
        }
        top_row = top_row.child(tab_bar);
    }

    kui_ui::div(ui)
        .w_full()
        .max_w(640.0)
        .p(card_pad)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(24.0)
        .child(top_row)
        .child(body)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:waffle-chart");
    let base = kui_ui::eid_hash("waffle-chart-demo");
    var tab: i64 = 0;
    var pinned: i64 = -1;
    var ptr_slot: i64 = -1;
    var key_cur = false;
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            tab = max(0, min(3, r.int_val & 7));
            pinned = ((r.int_val >> 3) & 15) - 1;
            ptr_slot = ((r.int_val >> 7) & 255) - 1;
            key_cur = r.bool_val;
        }
    }

    // Handle tab clicks BEFORE constructing country data (fixes 1-frame stale render bug).
    let tabs: (const u8[:])[4] = ["DE", "FR", "UK", "US"];
    var ti: i64 = 0;
    while ti < 4 {
        let tid = kui_ui::eid_index(kui_ui::eid_child(base, "tab"), ti);
        let key_act = ui.is_focused(tid)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
        if ui.was_clicked(tid) || (key_act && !ui.was_clicked_keyboard(tid)) {
            if tab != ti {
                tab = ti;
                pinned = -1;
                ptr_slot = -1;
                key_cur = false;
            }
        }
        ti += 1;
    }

    let unit = kui::tr(ui, "TWh", "太瓦时");
    let subtitle: u8[>..] = match tab {
        1 => str(kui::tr(ui, "France", "法国"), ", 494 ", unit),
        2 => str(kui::tr(ui, "United Kingdom", "英国"), ", 285 ", unit),
        3 => str(kui::tr(ui, "United States", "美国"), ", 4,178 ", unit),
        _ => str(kui::tr(ui, "Germany", "德国"), ", 507 ", unit),
    };

    let vals_de: f64[6] = [218.0, 20.0, 5.0, 76.0, 132.0, 56.0];
    let vals_fr: f64[6] = [69.0, 59.0, 321.0, 30.0, 5.0, 10.0];
    let vals_uk: f64[6] = [97.0, 6.0, 40.0, 100.0, 3.0, 39.0];
    let vals_us: f64[6] = [585.0, 251.0, 794.0, 1796.0, 668.0, 84.0];

    let ids: (const u8[:])[6] = ["wind-solar", "hydro", "nuclear", "gas", "coal", "other"];
    let labels: (const u8[:])[6] = [
        kui::tr(ui, "Wind and solar", "风能与太阳能"),
        kui::tr(ui, "Hydro", "水电"),
        kui::tr(ui, "Nuclear", "核电"),
        kui::tr(ui, "Gas", "燃气"),
        kui::tr(ui, "Coal", "煤电"),
        kui::tr(ui, "Other", "其他"),
    ];
    var cats: WaffleCategory[>..] = [];
    var ci: i64 = 0;
    while ci < 6 {
        let v = if tab == 1 { vals_fr[ci] } else if tab == 2 { vals_uk[ci] } else if tab == 3 { vals_us[ci] } else { vals_de[ci] };
        cats.push(category_new(ids[ci], labels[ci], v));
        ci += 1;
    }

    var wc = new("waffle-chart-demo", kui::tr(ui, "Electricity generation, 2023", "2023 年发电量"), subtitle, unit);
    wc.tab = tab;
    wc.pinned = pinned;
    wc.pointer_slot = ptr_slot;
    wc.key_cursor = key_cur;

    let el = render_waffle(wc, ui, cats, tabs);
    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.bool_val = wc.key_cursor;
        r.int_val = (wc.tab & 7) | (((wc.pinned + 1) & 15) << 3) | (((wc.pointer_slot + 1) & 255) << 7);
    }
    el
}
