// RadioCards — Descriptive radio cards with dynamic multi-column grid/list layout, RTL mirroring,
// 4-channel Oklab CardInk fades, shared gliding RingHighlight, and full roving keyboard navigation.
// Source-to-source pure-K port of KUI registry/src/components/radio_cards.rs & extra_story/selection_demos.rs.

namespace kui_radio_cards;

import std;
import math;
import dictionary;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.draw;
import engine.path;
import engine.style;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.color_motion;
import primitives.family;
import primitives.glyph;

enum RadioCardLayout {
    Grid,
    List,
}

struct RadioCardOption {
    key: const u8[:],
    label: const u8[:],
    detail: const u8[:] = "",
    price: const u8[:] = "",
    icon: kui::Glyph = kui::Glyph.Check,
    has_icon: bool = false,
    disabled: bool = false,
    disabled_reason: const u8[:] = "",
}

struct RadioCardChanged {
    key: const u8[:],
    index: i64,
}

struct RadioCards {
    id_str: const u8[:],
    label_str: const u8[:],
    name_str: const u8[:] = "",
    layout: RadioCardLayout = RadioCardLayout.Grid,
    selected: i64 = 0,
    active: i64 = 0,
    is_disabled: bool = false,
    required: bool = false,
    controlled: bool = false,
    min_column_width: f32 = 180.0,
    last_emitted_idx: i64 = -1,
}

struct CardInkSlot {
    init: bool = false,
    bg: kui::ColorFade = kui::ColorFade { from: kgpui::Hsla { .. }, to: kgpui::Hsla { .. }, at_secs: 0.0 },
    border: kui::ColorFade = kui::ColorFade { from: kgpui::Hsla { .. }, to: kgpui::Hsla { .. }, at_secs: 0.0 },
    ind_border: kui::ColorFade = kui::ColorFade { from: kgpui::Hsla { .. }, to: kgpui::Hsla { .. }, at_secs: 0.0 },
    ind_fill: kui::ColorFade = kui::ColorFade { from: kgpui::Hsla { .. }, to: kgpui::Hsla { .. }, at_secs: 0.0 },
    dot: kui_ui::Slide = kui_ui::Slide {},
}

struct RingHighlightState {
    initialized: bool = false,
    target_idx: i64 = -1,
    tx: f32 = 0.0,
    ty: f32 = 0.0,
    tw: f32 = 0.0,
    th: f32 = 0.0,
    x: kui_ui::Slide = kui_ui::Slide {},
    y: kui_ui::Slide = kui_ui::Slide {},
    w: kui_ui::Slide = kui_ui::Slide {},
    h: kui_ui::Slide = kui_ui::Slide {},
    fade: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    active_idx: i64 = -1,
    inks: CardInkSlot[24] = [CardInkSlot {}; 24],
}

var g_rc_state: dictionary<u64, RingHighlightState> = dictionary<u64, RingHighlightState> {};

fn option_new(key: const u8[:], label: const u8[:]) -> RadioCardOption {
    RadioCardOption {
        key: key,
        label: label,
        detail: "",
        price: "",
        icon: kui::Glyph.Check,
        has_icon: false,
        disabled: false,
        disabled_reason: "",
    }
}

fn with_detail(o: RadioCardOption, detail: const u8[:]) -> RadioCardOption { RadioCardOption { detail: detail, ..o } }
fn with_price(o: RadioCardOption, price: const u8[:]) -> RadioCardOption { RadioCardOption { price: price, ..o } }
fn with_icon(o: RadioCardOption, icon: kui::Glyph) -> RadioCardOption { RadioCardOption { icon: icon, has_icon: true, ..o } }
fn with_opt_disabled(o: RadioCardOption, d: bool = true) -> RadioCardOption { RadioCardOption { disabled: d, ..o } }
fn with_disabled_reason(o: RadioCardOption, reason: const u8[:]) -> RadioCardOption { RadioCardOption { disabled_reason: reason, ..o } }

fn new(
    id: const u8[:],
    label: const u8[:],
    layout: RadioCardLayout = RadioCardLayout.Grid,
    selected: i64 = 0,
) -> RadioCards {
    RadioCards {
        id_str: id,
        label_str: label,
        name_str: "",
        layout: layout,
        selected: selected,
        active: max(0, selected),
        is_disabled: false,
        required: false,
        controlled: false,
        min_column_width: 180.0,
        last_emitted_idx: -1,
    }
}

fn with_layout(rc: RadioCards, layout: RadioCardLayout) -> RadioCards {
    RadioCards { layout: layout, ..rc }
}

fn with_min_column_width(rc: RadioCards, w: f32) -> RadioCards {
    if is_finite(w) && w > 0.0 {
        return RadioCards { min_column_width: w, ..rc };
    }
    rc
}

fn with_selected_idx(rc: RadioCards, idx: i64) -> RadioCards {
    RadioCards { selected: idx, active: max(0, idx), ..rc }
}

fn with_disabled(rc: RadioCards, d: bool) -> RadioCards { RadioCards { is_disabled: d, ..rc } }
fn with_required(rc: RadioCards, req: bool) -> RadioCards { RadioCards { required: req, ..rc } }
fn with_controlled(rc: RadioCards, ctrl: bool) -> RadioCards { RadioCards { controlled: ctrl, ..rc } }
fn with_name(rc: RadioCards, name: const u8[:]) -> RadioCards { RadioCards { name_str: name, ..rc } }

fn is_valid(rc: const RadioCards&) -> bool {
    !rc.required || rc.selected >= 0
}

fn clear_selected(rc: RadioCards&) {
    rc.selected = -1;
}

fn set_selected_key(rc: RadioCards&, items: const RadioCardOption[:], key: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < items.len {
        if items[i].key == key {
            rc.selected = i;
            if !items[i].disabled { rc.active = i; }
            return true;
        }
        i += 1;
    }
    false
}

fn selected_key(rc: const RadioCards&, items: const RadioCardOption[:]) -> const u8[:], bool {
    if rc.selected >= 0 && rc.selected < items.len {
        return items[rc.selected].key, true;
    }
    return "", false;
}

fn form_value(rc: const RadioCards&, items: const RadioCardOption[:]) -> const u8[:], const u8[:] {
    let k, ok = selected_key(rc, items);
    return rc.name_str, if ok { k } else { "" };
}

fn first_enabled_idx(items: const RadioCardOption[:]) -> i64 {
    var i: i64 = 0;
    while i < items.len {
        if !items[i].disabled { return i; }
        i += 1;
    }
    -1
}

fn last_enabled_idx(items: const RadioCardOption[:]) -> i64 {
    var i = items.len - 1;
    while i >= 0 {
        if !items[i].disabled { return i; }
        i -= 1;
    }
    -1
}

fn step_enabled_idx(items: const RadioCardOption[:], from_i: i64, delta: i64) -> i64 {
    var enabled: i64[>..] = [];
    var i: i64 = 0;
    while i < items.len {
        if !items[i].disabled { enabled.push(i); }
        i += 1;
    }
    if enabled.len == 0 { return -1; }
    var pos: i64 = 0;
    i = 0;
    while i < enabled.len {
        if enabled[i] == from_i { pos = i; break; }
        i += 1;
    }
    let next_pos = (((pos + delta) % enabled.len) + enabled.len) % enabled.len;
    enabled[next_pos]
}

fn ring_rect(
    rs: RingHighlightState&,
    selected: i64,
    rx: f32,
    ry: f32,
    rw: f32,
    rh: f32,
    rm: bool,
) -> f32, f32, f32, f32, f32, bool {
    if !rs.initialized {
        rs.initialized = true;
        rs.target_idx = selected;
        rs.tx = rx;
        rs.ty = ry;
        rs.tw = rw;
        rs.th = rh;
        rs.x = kui_ui::slide_new(rx);
        rs.y = kui_ui::slide_new(ry);
        rs.w = kui_ui::slide_new(rw);
        rs.h = kui_ui::slide_new(rh);
        rs.fade = kui_ui::phase_clock_new();
        rs.fade.restart(rm);
    } else if rs.target_idx != selected {
        rs.target_idx = selected;
        rs.tx = rx;
        rs.ty = ry;
        rs.tw = rw;
        rs.th = rh;
        rs.x.duration(rx, 0.42, rm);
        rs.y.duration(ry, 0.42, rm);
        rs.w.duration(rw, 0.42, rm);
        rs.h.duration(rh, 0.42, rm);
    } else if abs(rs.tx - rx) > 0.5 || abs(rs.ty - ry) > 0.5 || abs(rs.tw - rw) > 0.5 || abs(rs.th - rh) > 0.5 {
        rs.tx = rx;
        rs.ty = ry;
        rs.tw = rw;
        rs.th = rh;
        rs.x.reset(rx);
        rs.y.reset(ry);
        rs.w.reset(rw);
        rs.h.reset(rh);
    }
    let xv, xa = rs.x.value(rm);
    let yv, ya = rs.y.value(rm);
    let wv, wa = rs.w.value(rm);
    let hv, ha = rs.h.value(rm);
    let fage, fact = rs.fade.time(0.16, rm);
    let alpha = if rm { 1.0 } else { kui_ui::standard_ease(kui_ui::clamp01(fage / 0.16)) };
    return xv, yv, max(0.0, wv), max(0.0, hv), alpha, xa || ya || wa || ha || fact;
}

fn select_index(rc: RadioCards&, rs: RingHighlightState&, ui: kui_ui::Ui&, base: u64, items: const RadioCardOption[:], idx: i64, keyboard: bool) -> bool {
    if idx < 0 || idx >= items.len { return false; }
    if rc.is_disabled || items[idx].disabled { return false; }
    rc.active = idx;
    rs.active_idx = idx;
    ui.set_focus(kui_ui::eid_child(base, items[idx].key), keyboard);
    if rc.selected != idx {
        rc.last_emitted_idx = idx;
        if !rc.controlled {
            rc.selected = idx;
        }
        return true;
    }
    false
}

fn render(rc: RadioCards&, ui: kui_ui::Ui&, items: const RadioCardOption[:]) -> kui_ui::El, bool {
    let t = kui::theme_global();
    let colors = t.tokens.colors;
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let rtl = ui.rtl || kui::ui_direction() == kui::UiDirection.Rtl;
    let now = kui_ui::now_secs();
    let base = kui_ui::eid_hash(rc.id_str);
    let anim_key = kui_ui::eid_index(base, ui.kg_session_id);
    var changed = false;
    rc.last_emitted_idx = -1;

    let rs .= g_rc_state.get_or_insert(anim_key, RingHighlightState { .. });
    let first_en = first_enabled_idx(items);
    if rs.active_idx < 0 || rs.active_idx >= items.len || items[rs.active_idx].disabled {
        if rc.selected >= 0 && rc.selected < items.len && !items[rc.selected].disabled {
            rs.active_idx = rc.selected;
        } else {
            rs.active_idx = max(0, first_en);
        }
    }
    rc.active = rs.active_idx;

    // Handle pointer clicks & keyboard navigation (exact radio_cards.rs:671-687, 884-941)
    var handled_key = false;
    var i: i64 = 0;
    while i < items.len {
        let item = items[i];
        let cid = kui_ui::eid_child(base, item.key);
        if !rc.is_disabled && !item.disabled {
            if ui.was_clicked_pointer(cid) {
                if select_index(rc, rs, ui, base, items, i, false) { changed = true; }
            }
            if !handled_key && ui.is_focused(cid) {
                rc.active = i;
                rs.active_idx = i;
                var target: i64 = -1;
                if ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" ") {
                    target = i;
                } else if ui.key_pressed_named("Right") {
                    target = step_enabled_idx(items, i, if rtl { -1 } else { 1 });
                } else if ui.key_pressed_named("Left") {
                    target = step_enabled_idx(items, i, if rtl { 1 } else { -1 });
                } else if ui.key_pressed_named("Down") {
                    target = step_enabled_idx(items, i, 1);
                } else if ui.key_pressed_named("Up") {
                    target = step_enabled_idx(items, i, -1);
                } else if ui.key_pressed_named("Home") {
                    target = first_en;
                } else if ui.key_pressed_named("End") {
                    target = last_enabled_idx(items);
                }
                if target >= 0 {
                    if select_index(rc, rs, ui, base, items, target, true) { changed = true; }
                    handled_key = true;
                }
            }
        }
        i += 1;
    }

    // Roving tab_stop: selected if enabled, else first enabled (exact radio_cards.rs:580)
    let tab_stop: i64 = if rc.selected >= 0 && rc.selected < items.len && !items[rc.selected].disabled {
        rc.selected
    } else if rc.active >= 0 && rc.active < items.len && !items[rc.active].disabled {
        rc.active
    } else {
        first_en
    };

    let is_list = rc.layout == RadioCardLayout.List;
    let cont_b = ui.bounds_of(base);
    let min_col_w = if is_finite(rc.min_column_width) && rc.min_column_width > 0.0 { rc.min_column_width } else { 180.0 };
    let avail_w: f32 = if cont_b.size.width > 10.0 {
        cont_b.size.width
    } else {
        max(180.0, ui.viewport_w - 40.0)
    };
    let cols: i64 = if is_list {
        1
    } else {
        max(1, floor((avail_w + 10.0) / (min_col_w + 10.0)) as i64)
    };

    var cards = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .gap(if is_list { 8.0 } else { 10.0 });

    var need_anim = false;
    let fade_dur: f32 = if rm { 0.0 } else { 0.16 };

    i = 0;
    while i < items.len {
        var row = kui_ui::div(ui).w_full().flex_row().items_stretch().gap(10.0);
        if rtl && !is_list && cols > 1 {
            ui.nodes[row.idx].style.flex_dir = kui_ui::FlexDir.RowReverse;
        }
        var col_i: i64 = 0;
        while col_i < cols && i < items.len {
            let item = items[i];
            let cid = kui_ui::eid_child(base, item.key);
            let sel = rc.selected == i;
            let off = rc.is_disabled || item.disabled;
            let hovered = !off && ui.is_hovered(cid);
            let pressed = !off && ui.is_pressed(cid);
            let focus_vis = !off && ui.is_focus_visible(cid);

            let bg_tgt = if off || (!sel && (pressed || focus_vis)) {
                colors.surface_muted
            } else {
                colors.surface
            };
            let border_tgt = if off || sel {
                colors.border
            } else if hovered || pressed || focus_vis {
                colors.border_strong
            } else {
                colors.border
            };
            let ind_b_tgt = if sel {
                colors.accent
            } else if off {
                colors.border
            } else {
                colors.border_strong
            };
            let ind_f_tgt = if sel { colors.accent } else { kgpui::transparent_black() };

            var bg_c = bg_tgt;
            var bc_c = border_tgt;
            var ind_b = ind_b_tgt;
            var ind_f = ind_f_tgt;
            var dot_t: f32 = if sel { 1.0 } else { 0.0 };

            if i < 24 {
                if !rs.inks[i].init {
                    rs.inks[i].init = true;
                    rs.inks[i].bg = kui::ColorFade { from: bg_tgt, to: bg_tgt, at_secs: now };
                    rs.inks[i].border = kui::ColorFade { from: border_tgt, to: border_tgt, at_secs: now };
                    rs.inks[i].ind_border = kui::ColorFade { from: ind_b_tgt, to: ind_b_tgt, at_secs: now };
                    rs.inks[i].ind_fill = kui::ColorFade { from: ind_f_tgt, to: ind_f_tgt, at_secs: now };
                    rs.inks[i].dot = kui_ui::slide_new(if sel { 1.0 } else { 0.0 });
                }
                let c1, a1 = kui::fade_retarget(rs.inks[i].bg, bg_tgt, now, fade_dur);
                let c2, a2 = kui::fade_retarget(rs.inks[i].border, border_tgt, now, fade_dur);
                let c3, a3 = kui::fade_retarget(rs.inks[i].ind_border, ind_b_tgt, now, fade_dur);
                let c4, a4 = kui::fade_retarget(rs.inks[i].ind_fill, ind_f_tgt, now, fade_dur);
                rs.inks[i].dot.duration(if sel { 1.0 } else { 0.0 }, 0.26, rm);
                let dv, da = rs.inks[i].dot.value(rm);
                bg_c = c1;
                bc_c = c2;
                ind_b = c3;
                ind_f = c4;
                dot_t = kui_ui::clamp01(dv);
                if a1 || a2 || a3 || a4 || da { need_anim = true; }
            }

            let detail_txt: const u8[:] = if off && item.disabled_reason.len > 0 {
                item.disabled_reason
            } else {
                item.detail
            };
            let aria_desc: const u8[:] = if off && detail_txt.len == 0 {
                kui::tr(ui, "Disabled", "不可用")
            } else {
                detail_txt
            };

            var indicator = kui_ui::div(ui)
                .flex_none()
                .size(18.0)
                .rounded_full()
                .border(1.5)
                .border_color(ind_b)
                .bg(ind_f)
                .flex_row()
                .items_center()
                .justify_center();
            if dot_t > 0.02 {
                indicator = indicator.child(
                    kui_ui::div(ui)
                        .size(6.0 * dot_t)
                        .rounded_full()
                        .bg(colors.accent_foreground),
                );
            }

            let title_col = if off { colors.text_muted } else { colors.foreground };
            var title_row = kui_ui::div(ui)
                .min_w_0()
                .flex_row()
                .items_center()
                .gap(8.0);
            if rtl { ui.nodes[title_row.idx].style.flex_dir = kui_ui::FlexDir.RowReverse; }
            if item.has_icon {
                let icon_col = if sel { colors.foreground } else { colors.text_secondary };
                title_row = title_row.child(kui::glyph_icon(ui, item.icon, 18.0, icon_col));
            }
            title_row = title_row.child(
                kui_ui::text_el(ui, item.label)
                    .min_w_0()
                    .truncate()
                    .text_size(14.0)
                    .line_height(19.6)
                    .font_medium()
                    .text_color(title_col),
            );

            var body = kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .gap(2.0)
                .child(title_row);
            if rtl { body = body.text_right(); }
            if detail_txt.len > 0 {
                var d_el = kui_ui::text_el(ui, detail_txt)
                    .text_size(12.0)
                    .line_height(16.8)
                    .text_color(colors.text_secondary);
                if rtl { d_el = d_el.text_right(); }
                body = body.child(d_el);
            }

            // Constant 1px border (no 1px->2px layout shift; RingHighlight overlay draws 1.5px accent ring)
            var card = kui_ui::div(ui)
                .id_u64(cid)
                .role(kgpui::Role.RadioButton)
                .aria_label(item.label)
                .when(aria_desc.len > 0) { it.aria_description(aria_desc) }
                .checked(sel)
                .disabled(off)
                .tab_index(if !off && i == tab_stop { 0 } else { -1 })
                .relative()
                .flex_1()
                .min_w_0()
                .rounded(r)
                .bg(bg_c)
                .border_1()
                .border_color(bc_c)
                .focus_ring(colors.focus_outline);
            if !off {
                card = card.cursor_pointer();
            } else {
                card = card.cursor(kgpui::CursorStyle.Arrow);
            }

            if is_list {
                card = card
                    .flex_row()
                    .items_center()
                    .pl(14.0)
                    .pr(16.0)
                    .py_pad(13.0)
                    .gap(12.0)
                    .child(indicator)
                    .child(body);
                if rtl { ui.nodes[card.idx].style.flex_dir = kui_ui::FlexDir.RowReverse; }
                if item.price.len > 0 {
                    card = card.child(
                        kui_ui::text_el(ui, item.price)
                            .flex_none()
                            .text_size(14.0)
                            .font_medium()
                            .text_color(title_col)
                            .whitespace_nowrap(),
                    );
                }
            } else {
                var head = kui_ui::div(ui)
                    .w_full()
                    .flex_1()
                    .flex_row()
                    .items_start()
                    .gap(12.0)
                    .child(body)
                    .child(indicator.mt(1.0));
                if rtl { ui.nodes[head.idx].style.flex_dir = kui_ui::FlexDir.RowReverse; }
                card = card
                    .flex_col()
                    .items_stretch()
                    .px_pad(16.0)
                    .py_pad(14.0)
                    .gap(4.0)
                    .child(head);
                if item.price.len > 0 {
                    var pr_el = kui_ui::text_el(ui, item.price)
                        .mt(10.0)
                        .flex_none()
                        .text_size(18.0)
                        .line_height(25.2)
                        .text_color(title_col)
                        .whitespace_nowrap();
                    if rtl { pr_el = pr_el.text_right(); }
                    card = card.child(pr_el);
                }
            }

            row = row.child(card);
            i += 1;
            col_i += 1;
        }
        // Keep odd trailing grid cards at exact single-column width (exact radio_cards.rs:812)
        // Match card horizontal inset_span (px_pad 16 + border 1) so flex_1 splits equally.
        while !is_list && col_i < cols {
            row = row.child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .px_pad(16.0)
                    .border_1()
                    .border_color(kgpui::transparent_black()),
            );
            col_i += 1;
        }
        cards = cards.child(row);
    }

    // Shared gliding 1.5px accent selection ring overlay (exact radio_cards.rs:723-751)
    var root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.RadioGroup)
        .aria_label(rc.label_str)
        .relative()
        .w_full()
        .child(cards);

    if rc.selected >= 0 && rc.selected < items.len {
        let sel_cid = kui_ui::eid_child(base, items[rc.selected].key);
        let sb = ui.bounds_of(sel_cid);
        if cont_b.size.width > 10.0 && sb.size.width > 10.0 && sb.size.height > 10.0 {
            let rel_x = sb.origin.x - cont_b.origin.x;
            let rel_y = sb.origin.y - cont_b.origin.y;
            let rx, ry, rw, rh, ra, ranim = ring_rect(rs, rc.selected, rel_x, rel_y, sb.size.width, sb.size.height, rm);
            if ranim { need_anim = true; }
            if rw > 1.0 && rh > 1.0 && ra > 0.005 {
                var dl = kui_ui::DrawList { .. };
                var pb = kui_ui::PathBuilder { .. };
                pb.add_rounded_rect(rx + 0.75, ry + 0.75, max(1.0, rw - 1.5), max(1.0, rh - 1.5), r, r);
                pb.stroke_into(dl, 1.5, colors.accent.opacity(ra), true);
                root = root.child(
                    kui_ui::canvas_el(ui, cont_b.size.width, cont_b.size.height, dl.vertices)
                        .absolute()
                        .top(0.0)
                        .left(0.0),
                );
            }
        }
    }

    if need_anim { ui.request_animation_frame(); }
    return root, changed;
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let colors = kui::theme_global().tokens.colors;
    let s_plan = kui_ui::eid_hash("demo:radio-cards:plan");
    let s_del = kui_ui::eid_hash("demo:radio-cards:delivery");

    var plan_sel: i64 = 1;
    var del_sel: i64 = 0;
    {
        let sp .= ui.state_of(s_plan);
        if !sp.initialized { sp.initialized = true; sp.int_val = 1; }
        plan_sel = sp.int_val;
    }
    {
        let sd .= ui.state_of(s_del);
        if !sd.initialized { sd.initialized = true; sd.int_val = 0; }
        del_sel = sd.int_val;
    }

    let plan_items: RadioCardOption[4] = [
        option_new("one", kui::tr(ui, "One bag", "一袋"))
            .with_detail(kui::tr(ui, "12 oz, whole bean", "12 盎司，整豆"))
            .with_price("$18"),
        option_new("two", kui::tr(ui, "Two bags", "两袋"))
            .with_detail(kui::tr(ui, "Two origins each month", "每月两种产地"))
            .with_price("$34"),
        option_new("bulk", kui::tr(ui, "Bulk", "大包装"))
            .with_detail(kui::tr(ui, "5 lb for the office", "办公室用 5 磅装"))
            .with_price("$72"),
        option_new("decaf", kui::tr(ui, "Decaf", "低因"))
            .with_price("$19")
            .with_opt_disabled(true)
            .with_disabled_reason(kui::tr(ui, "Back in stock October 14", "10 月 14 日补货")),
    ];

    let del_items: RadioCardOption[4] = [
        option_new("standard", kui::tr(ui, "Standard", "标准配送"))
            .with_detail(kui::tr(ui, "5 to 7 business days", "5 至 7 个工作日"))
            .with_price(kui::tr(ui, "Free", "免费")),
        option_new("express", kui::tr(ui, "Express", "快递"))
            .with_detail(kui::tr(ui, "2 business days", "2 个工作日"))
            .with_price("$12"),
        option_new("overnight", kui::tr(ui, "Overnight", "次日送达"))
            .with_detail(kui::tr(ui, "Tomorrow by 10 am", "明天上午 10 点前"))
            .with_price("$29"),
        option_new("pickup", kui::tr(ui, "Pickup", "自取"))
            .with_price(kui::tr(ui, "Free", "免费"))
            .with_opt_disabled(true)
            .with_disabled_reason(kui::tr(ui, "Not available for your address", "你的地址暂不支持")),
    ];

    var rc_plan = new("plan", kui::tr(ui, "Plan", "方案"), RadioCardLayout.Grid, plan_sel);
    let plan_el, _ = rc_plan.render(ui, plan_items);

    var rc_del = new("delivery", kui::tr(ui, "Delivery", "配送"), RadioCardLayout.List, del_sel);
    let del_el, _ = rc_del.render(ui, del_items);

    {
        let sp2 .= ui.state_of(s_plan);
        sp2.int_val = rc_plan.selected;
    }
    {
        let sd2 .= ui.state_of(s_del);
        sd2.int_val = rc_del.selected;
    }

    kui_ui::div(ui)
        .w_full()
        .max_w(680.0)
        .p(20.0)
        .flex_col()
        .gap(24.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_col()
                .gap(8.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Plan", "方案")).text_size(14.0).font_medium().text_color(colors.foreground))
                .child(plan_el),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_col()
                .gap(8.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Delivery", "配送")).text_size(14.0).font_medium().text_color(colors.foreground))
                .child(del_el),
        )
}
