// ToggleGroup — A compact single- or multiple-selection toggle group with measured-bounds gliding highlight,
// joined active fills, roving tabindex, and full keyboard navigation.
// Source-to-source pure-K port of KUI registry/src/components/toggle_group.rs & extra_story/inputs.rs.

namespace kui_toggle_group;

import std;
import math;
import dictionary;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import engine.text;
import foundation.tokens;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;
import primitives.glyph;

enum ToggleMode {
    Single,
    Multiple,
}

struct ToggleOption {
    key: const u8[:],
    label: const u8[:],
    icon: kui::Glyph = kui::Glyph.Check,
    has_icon: bool = false,
    icon_only: bool = false,
    disabled: bool = false,
}

struct ToggleChanged {
    selected_mask: u64,
}

struct ToggleGroup {
    id_str: const u8[:],
    label_str: const u8[:],
    mode: ToggleMode = ToggleMode.Single,
    selected_mask: u64 = 1,
    active: i64 = 0,
    is_disabled: bool = false,
}

struct ToggleHighlightState {
    initialized: bool = false,
    target_idx: i64 = -1,
    target_x: f32 = 0.0,
    target_w: f32 = 0.0,
    x: kui_ui::Slide = kui_ui::Slide {},
    w: kui_ui::Slide = kui_ui::Slide {},
    active_idx: i64 = -1,
}

var g_tg_state: dictionary<u64, ToggleHighlightState> = dictionary<u64, ToggleHighlightState> {};

fn option_new(key: const u8[:], label: const u8[:]) -> ToggleOption {
    ToggleOption {
        key: key,
        label: label,
        icon: kui::Glyph.Check,
        has_icon: false,
        icon_only: false,
        disabled: false,
    }
}

fn with_icon(opt: ToggleOption, icon: kui::Glyph) -> ToggleOption {
    ToggleOption { icon: icon, has_icon: true, ..opt }
}

fn with_icon_only(opt: ToggleOption, on: bool = true) -> ToggleOption {
    ToggleOption { icon_only: on, ..opt }
}

fn with_opt_disabled(opt: ToggleOption, d: bool = true) -> ToggleOption {
    ToggleOption { disabled: d, ..opt }
}

fn new(
    id: const u8[:],
    label: const u8[:] = "Alignment",
    mode: ToggleMode = ToggleMode.Single,
    selected_mask: u64 = 1,
) -> ToggleGroup {
    ToggleGroup {
        id_str: id,
        label_str: label,
        mode: mode,
        selected_mask: selected_mask,
        active: 0,
        is_disabled: false,
    }
}

fn with_disabled(tg: ToggleGroup, d: bool) -> ToggleGroup {
    ToggleGroup { is_disabled: d, ..tg }
}

fn with_selected_mask(tg: ToggleGroup, mask: u64) -> ToggleGroup {
    ToggleGroup { selected_mask: mask, ..tg }
}

fn is_selected_idx(tg: const ToggleGroup&, i: i64) -> bool {
    if i < 0 { return false; }
    let bit: u64 = 1 << ((i % 63) as u64);
    (tg.selected_mask & bit) != 0
}

fn first_enabled_idx(items: const ToggleOption[:]) -> i64 {
    var i: i64 = 0;
    while i < items.len {
        if !items[i].disabled { return i; }
        i += 1;
    }
    0
}

fn last_enabled_idx(items: const ToggleOption[:]) -> i64 {
    var i = items.len - 1;
    while i >= 0 {
        if !items[i].disabled { return i; }
        i -= 1;
    }
    0
}

fn step_enabled_idx(items: const ToggleOption[:], from_i: i64, delta: i64) -> i64 {
    var enabled: i64[>..] = [];
    var i: i64 = 0;
    while i < items.len {
        if !items[i].disabled { enabled.push(i); }
        i += 1;
    }
    if enabled.len == 0 { return from_i; }
    var pos: i64 = 0;
    i = 0;
    while i < enabled.len {
        if enabled[i] == from_i { pos = i; break; }
        i += 1;
    }
    let next_pos = (((pos + delta) % enabled.len) + enabled.len) % enabled.len;
    enabled[next_pos]
}

// Track actual laid-out bounds: snap on first frame or resize of same index; glide 0.42s on index change.
fn tg_highlight_rect(
    hs: ToggleHighlightState&,
    selected: i64,
    rel_x: f32,
    rel_w: f32,
    rm: bool,
) -> f32, f32, bool {
    if !hs.initialized {
        hs.initialized = true;
        hs.target_idx = selected;
        hs.target_x = rel_x;
        hs.target_w = rel_w;
        hs.x = kui_ui::slide_new(rel_x);
        hs.w = kui_ui::slide_new(rel_w);
        return rel_x, rel_w, false;
    }
    if hs.target_idx != selected {
        hs.target_idx = selected;
        hs.target_x = rel_x;
        hs.target_w = rel_w;
        hs.x.duration(rel_x, 0.42, rm);
        hs.w.duration(rel_w, 0.42, rm);
    } else if abs(hs.target_x - rel_x) > 0.5 || abs(hs.target_w - rel_w) > 0.5 {
        hs.target_x = rel_x;
        hs.target_w = rel_w;
        hs.x.reset(rel_x);
        hs.w.reset(rel_w);
    }
    let xv, xa = hs.x.value(rm);
    let wv, wa = hs.w.value(rm);
    return xv, max(0.0, wv), xa || wa;
}

fn render(tg: ToggleGroup&, ui: kui_ui::Ui&, items: const ToggleOption[:]) -> kui_ui::El, bool {
    let p = kui::paint_get();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let r = kui::surface_radius();
    let item_r = max(0.0, r - 3.0);
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(tg.id_str);
    let anim_key = kui_ui::eid_index(base, ui.kg_session_id);
    var changed = false;

    let hs .= g_tg_state.get_or_insert(anim_key, ToggleHighlightState { .. });
    if hs.active_idx < 0 || hs.active_idx >= items.len || items[hs.active_idx].disabled {
        var init_act = first_enabled_idx(items);
        var si: i64 = 0;
        while si < items.len {
            if tg.is_selected_idx(si) && !items[si].disabled {
                init_act = si;
                break;
            }
            si += 1;
        }
        hs.active_idx = init_act;
    }
    tg.active = hs.active_idx;

    // Handle clicks & roving keyboard navigation (exact toggle_group.rs:212-231, 345-379)
    var handled_key = false;
    var i: i64 = 0;
    while i < items.len {
        let opt = items[i];
        let cid = kui_ui::eid_child(base, opt.key);
        if !tg.is_disabled && !opt.disabled {
            if ui.was_clicked_pointer(cid) {
                tg.active = i;
                hs.active_idx = i;
                let bit: u64 = 1 << ((i % 63) as u64);
                if tg.mode == ToggleMode.Single {
                    if tg.selected_mask != bit {
                        tg.selected_mask = bit;
                        changed = true;
                    }
                } else {
                    tg.selected_mask ^= bit;
                    changed = true;
                }
            }
            if !handled_key && ui.is_focused(cid) {
                if ui.was_clicked_keyboard(cid)
                    || ui.key_pressed_named("Return")
                    || ui.key_pressed_named("Enter")
                    || ui.key_pressed_named("Space")
                    || ui.key_pressed_named(" ")
                {
                    tg.active = i;
                    hs.active_idx = i;
                    let bit: u64 = 1 << ((i % 63) as u64);
                    if tg.mode == ToggleMode.Single {
                        if tg.selected_mask != bit {
                            tg.selected_mask = bit;
                            changed = true;
                        }
                    } else {
                        tg.selected_mask ^= bit;
                        changed = true;
                    }
                    handled_key = true;
                } else {
                    var nav_target: i64 = -1;
                    if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") {
                        nav_target = step_enabled_idx(items, i, -1);
                    } else if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") {
                        nav_target = step_enabled_idx(items, i, 1);
                    } else if ui.key_pressed_named("Home") {
                        nav_target = first_enabled_idx(items);
                    } else if ui.key_pressed_named("End") {
                        nav_target = last_enabled_idx(items);
                    }
                    if nav_target >= 0 && nav_target < items.len {
                        tg.active = nav_target;
                        hs.active_idx = nav_target;
                        let next_cid = kui_ui::eid_child(base, items[nav_target].key);
                        ui.set_focus(next_cid, true);
                        if tg.mode == ToggleMode.Single {
                            let bit: u64 = 1 << ((nav_target % 63) as u64);
                            if tg.selected_mask != bit {
                                tg.selected_mask = bit;
                                changed = true;
                            }
                        }
                        handled_key = true;
                    }
                }
            }
        }
        i += 1;
    }

    let fill_color = p.panel.blend(p.ink.opacity(if dark { 0.14 } else { 0.11 }));

    var sel_idx: i64 = -1;
    var est_x: f32 = 4.0;
    var est_w: f32 = 36.0;
    var cur_x: f32 = 4.0;
    i = 0;
    while i < items.len {
        let opt = items[i];
        let show_text = !(opt.icon_only && opt.has_icon);
        var w_est: f32 = 36.0;
        if show_text {
            let tw = ceil(kui::label_advance(opt.label, 14.0));
            w_est = max(36.0, tw + 20.0 + (if opt.has_icon { 22.0 } else { 0.0 }));
        }
        if tg.mode == ToggleMode.Single && tg.is_selected_idx(i) && sel_idx < 0 {
            sel_idx = i;
            est_x = cur_x;
            est_w = w_est;
        }
        cur_x += w_est + 2.0;
        i += 1;
    }

    var bar = kui_ui::div(ui)
        .id_u64(base)
        .role(if tg.mode == ToggleMode.Single { kgpui::Role.RadioGroup } else { kgpui::Role.Group })
        .aria_label(tg.label_str)
        .relative()
        .flex_none()
        .p(3.0)
        .rounded(r)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_row()
        .items_center()
        .gap(2.0);

    if tg.mode == ToggleMode.Single && sel_idx >= 0 {
        let bar_b = ui.bounds_of(base);
        let sel_cid = kui_ui::eid_child(base, items[sel_idx].key);
        let sel_b = ui.bounds_of(sel_cid);
        let use_meas = bar_b.size.width > 10.0 && sel_b.size.width > 10.0;
        let rel_x: f32 = if use_meas { sel_b.origin.x - bar_b.origin.x } else { est_x };
        let rel_w: f32 = if use_meas { sel_b.size.width } else { est_w };
        let hx, hw, hanim = tg_highlight_rect(hs, sel_idx, rel_x, rel_w, rm);
        if hanim { ui.request_animation_frame(); }
        let pill_r = min(item_r, min(hw * 0.5, 18.0));
        bar = bar.child(
            kui_ui::div(ui)
                .absolute()
                .left(hx)
                .top(4.0)
                .w(hw)
                .h(36.0)
                .rounded(pill_r)
                .bg(fill_color),
        );
    }

    i = 0;
    while i < items.len {
        let opt = items[i];
        let cid = kui_ui::eid_child(base, opt.key);
        let active = tg.is_selected_idx(i);
        let prev_active = i > 0 && tg.is_selected_idx(i - 1);
        let next_active = i + 1 < items.len && tg.is_selected_idx(i + 1);
        let off = tg.is_disabled || opt.disabled;
        let show_text = !(opt.icon_only && opt.has_icon);
        let hov = !off && ui.is_hovered(cid);

        var fill_t: f32 = if active { 1.0 } else { 0.0 };
        {
            let cst .= ui.state_of(cid);
            if !cst.initialized {
                cst.initialized = true;
                cst.primary_slide.reset(fill_t);
            }
            cst.primary_slide.duration(if active { 1.0 } else { 0.0 }, 0.16, rm);
            let fv, fa = cst.primary_slide.value(rm);
            fill_t = kui_ui::clamp01(fv);
            if fa { ui.request_animation_frame(); }
        }

        let ink = if active || hov { p.ink } else { p.secondary };
        var cell = kui_ui::div(ui)
            .id_u64(cid)
            .role(if tg.mode == ToggleMode.Single { kgpui::Role.RadioButton } else { kgpui::Role.Button })
            .aria_label(opt.label)
            .checked(active)
            .disabled(off)
            .tab_index(if !off && i == tg.active { 0 } else { -1 })
            .relative()
            .flex_none()
            .min_w(36.0)
            .h(36.0)
            .px_pad(if show_text { 10.0 } else { 0.0 })
            .rounded(item_r)
            .flex_row()
            .items_center()
            .justify_center()
            .gap(6.0)
            .focus_ring(p.focus);

        if tg.mode == ToggleMode.Multiple {
            cell = cell.bg(fill_color.opacity(fill_t));
            if active && prev_active {
                // Compensate -2px left margin with +2px left padding (exact toggle_group.rs:322-327)
                cell = cell
                    .rounded_tl(0.0)
                    .rounded_bl(0.0)
                    .ml(-2.0)
                    .pl(if show_text { 12.0 } else { 2.0 });
            }
            if active && next_active {
                cell = cell.rounded_tr(0.0).rounded_br(0.0);
            }
        } else {
            cell = cell.bg(kgpui::transparent_black());
        }

        if off {
            cell = cell.opacity(0.45).cursor(kgpui::CursorStyle.Arrow);
        } else {
            cell = cell.cursor_pointer();
            if !active { cell = cell.hover_bg(p.tray); }
        }

        if opt.has_icon {
            cell = cell.child(kui::glyph_icon(ui, opt.icon, 16.0, ink));
        }
        if show_text {
            cell = cell.child(
                kui_ui::text_el(ui, opt.label)
                    .text_size(14.0)
                    .line_height(14.0)
                    .font_medium()
                    .text_color(ink)
                    .whitespace_nowrap(),
            );
        }
        bar = bar.child(cell);
        i += 1;
    }

    if tg.is_disabled { bar = bar.opacity(0.52); }
    return bar, changed;
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let s_align = kui_ui::eid_hash("demo:toggle-group:align");
    let s_fmt = kui_ui::eid_hash("demo:toggle-group:fmt");

    var align_mask: u64 = 1;
    var fmt_mask: u64 = 1;
    {
        let sa .= ui.state_of(s_align);
        if !sa.initialized { sa.initialized = true; sa.int_val = 1; }
        align_mask = sa.int_val as u64;
    }
    {
        let sf .= ui.state_of(s_fmt);
        if !sf.initialized { sf.initialized = true; sf.int_val = 1; }
        fmt_mask = sf.int_val as u64;
    }

    let align_opts: ToggleOption[3] = [
        option_new("left", kui::tr(ui, "Left", "左对齐")),
        option_new("center", kui::tr(ui, "Center", "居中")),
        option_new("right", kui::tr(ui, "Right", "右对齐")),
    ];
    let fmt_opts: ToggleOption[3] = [
        option_new("bold", kui::tr(ui, "Bold", "粗体")),
        option_new("italic", kui::tr(ui, "Italic", "斜体")),
        option_new("underline", kui::tr(ui, "Underline", "下划线")),
    ];

    var tg_a = new("tg-align", kui::tr(ui, "Alignment", "对齐方式"), ToggleMode.Single, align_mask);
    let el_a, _ = tg_a.render(ui, align_opts);

    var tg_f = new("tg-fmt", kui::tr(ui, "Formatting", "格式"), ToggleMode.Multiple, fmt_mask);
    let el_f, _ = tg_f.render(ui, fmt_opts);

    {
        let sa2 .= ui.state_of(s_align);
        sa2.int_val = tg_a.selected_mask as i64;
    }
    {
        let sf2 .= ui.state_of(s_fmt);
        sf2.int_val = tg_f.selected_mask as i64;
    }

    let is_bold = (tg_f.selected_mask & 1) != 0;
    let is_italic = (tg_f.selected_mask & 2) != 0;
    let is_underline = (tg_f.selected_mask & 4) != 0;
    let align_center = (tg_a.selected_mask & 2) != 0;
    let align_right = (tg_a.selected_mask & 4) != 0;

    let sample = kui::tr(
        ui,
        "Our spring release is about the details people touch every day: faster search, calmer notifications, and a sidebar that remembers where you left off.",
        "春季版本聚焦每个人每天都会触碰的细节：更快的搜索、更安静的通知，以及会记住上次停留在哪里的侧边栏。",
    );

    let wt = if is_bold { kui_ui::FontWeight.SemiBold } else { kui_ui::FontWeight.Regular };
    let para_w = min(470.0, max(220.0, ui.viewport_w - 72.0));

    // Render per-line wrapped paragraph so underline sits cleanly under each text line (not under the box)
    var para_wrap = kui_ui::div(ui).w_full().min_h(76.0).flex_col();
    if is_underline {
        var ed = kgpui::Editor { .. };
        var rows: kgpui::TextLine[>..<] = [];
        var edges: f32[>..<] = [];
        if ed.load_text(sample) {
            var bi: i64 = 1;
            while bi < ed.boundaries.len {
                let cluster = sample[ed.boundaries[bi - 1]..ed.boundaries[bi]];
                edges.push(0.0);
                edges.push(kui_ui::measure_text_width(cluster, 15.0, kui_ui::FontFamily.Sans, wt));
                bi += 1;
            }
            if ed.plan_rows(edges, max(1.0, para_w), rows) {
                var ri: i64 = 0;
                while ri < rows.len {
                    let s_i = ed.boundaries[rows[ri].start];
                    var e_i = ed.boundaries[rows[ri].end];
                    while e_i > s_i && sample[e_i - 1] == ' ' { e_i -= 1; }
                    let seg = sample[s_i..e_i];
                    var row_el = kui_ui::div(ui)
                        .w_full()
                        .h(24.0)
                        .flex_row()
                        .items_center()
                        .when(align_center) { it.justify_center() }
                        .when(align_right) { it.justify_end() }
                        .child(
                            kui_ui::div(ui)
                                .relative()
                                .flex_none()
                                .child(
                                    kui_ui::text_el(ui, seg)
                                        .text_size(15.0)
                                        .line_height(24.0)
                                        .font_weight(wt)
                                        .text_color(p.ink)
                                        .whitespace_nowrap(),
                                )
                                .child(
                                    kui_ui::div(ui)
                                        .absolute()
                                        .left(0.0)
                                        .right(0.0)
                                        .bottom(3.0)
                                        .h(1.0)
                                        .bg(p.ink.opacity(0.8)),
                                ),
                        );
                    para_wrap = para_wrap.child(row_el);
                    ri += 1;
                }
            }
        }
    } else {
        var para = kui_ui::text_el(ui, sample)
            .w_full()
            .text_size(15.0)
            .line_height(24.0)
            .font_weight(wt)
            .text_color(p.ink);
        if align_center { para = para.text_center(); }
        else if align_right { para = para.text_right(); }
        para_wrap = para_wrap.child(para);
    }
    let _ = is_italic;

    kui_ui::div(ui)
        .w_full()
        .max_w(510.0)
        .rounded(r)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .overflow_hidden()
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(14.0)
                .py_pad(12.0)
                .border_b_1()
                .border_color(p.line)
                .bg(p.panel.blend(p.stage.opacity(0.35)))
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(el_a)
                .child(el_f),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .p(20.0)
                .flex_col()
                .gap(10.0)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .justify_between()
                        .gap(8.0)
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Release note · Paragraph", "发布说明 · 正文段落")).text_size(12.0).text_color(p.faint).whitespace_nowrap())
                        .child(kui_ui::text_el(ui, "15 px / 24 px").text_size(12.0).font_mono().text_color(p.faint).whitespace_nowrap()),
                )
                .child(para_wrap),
        )
}
