// MegaMenuMorph — Reusable responsive navigation bar with a shared floating morphing dropdown panel,
// gliding vector caret, hover intent with safe triangle, crossfade transitions, multi-group columns,
// feature highlight card (desktop + compact sheet), outside-click dismissal, and full keyboard navigation.
// Exact 1:1 pure-K source-to-source port of KUI registry/src/components/mega_menu_morph.rs
// and apps/story/src/extra_story/inputs.rs (MegaExample).

namespace kui_mega_menu_morph;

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
import engine.text;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.kense_mark;

let PANEL_PADDING: f32 = 12.0;
let COLUMN_GAP: f32 = 8.0;
let GROUP_WIDTH: f32 = 250.0;
let GROUP_MIN_WIDTH: f32 = 156.0;
let FEATURE_WIDTH: f32 = 216.0;

struct MegaMenuLink {
    id: const u8[:],
    label: const u8[:],
    description: const u8[:] = "",
}

struct MegaMenuGroup {
    title: const u8[:],
    link_start: i64 = 0,
    link_count: i64 = 0,
}

struct MegaMenuFeature {
    id: const u8[:],
    title: const u8[:],
    description: const u8[:] = "",
    action: const u8[:] = "",
}

struct MegaMenuSection {
    id: const u8[:],
    label: const u8[:],
    group_start: i64 = 0,
    group_count: i64 = 0,
    feature_idx: i64 = -1, // -1 if none
}

struct MegaMenuNavigate {
    fired: bool = false,
    id: u8[..64] = [],
}

struct MegaMenuMorph {
    id_str: const u8[:],
    brand: const u8[:] = "Kense",
    brand_id: const u8[:] = "brand",
    primary_id: const u8[:] = "",
    primary_label: const u8[:] = "",
    compact_below: f32 = 640.0,
    open: i64 = -1,
    previous: i64 = -1,
    compact_open: bool = false,
    panel_dir: f32 = 1.0,
    switch_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    just_opened: bool = false,
    // Hover intent & safe triangle state
    prev_mouse: kgpui::Point = kgpui::Point { x: -1000.0, y: -1000.0 },
    hover_pending_sec: i64 = -1,
    hover_scheduled_at: f64 = -1.0,
    hover_delay_s: f64 = 0.09,
    close_pending: bool = false,
    close_scheduled_at: f64 = -1.0,
    measured_heights: f32[..8] = [],
}

fn new(id: const u8[:], brand: const u8[:]) -> MegaMenuMorph {
    MegaMenuMorph {
        id_str: id,
        brand: brand,
        brand_id: "brand",
        primary_id: "",
        primary_label: "",
        compact_below: 640.0,
        open: -1,
        previous: -1,
        compact_open: false,
        panel_dir: 1.0,
        switch_clock: kui_ui::phase_clock_new(),
        just_opened: false,
        prev_mouse: kgpui::Point { x: -1000.0, y: -1000.0 },
        hover_pending_sec: -1,
        hover_scheduled_at: -1.0,
        hover_delay_s: 0.09,
        close_pending: false,
        close_scheduled_at: -1.0,
        measured_heights: [],
    }
}

fn with_brand_id(mm: MegaMenuMorph, id: const u8[:]) -> MegaMenuMorph {
    MegaMenuMorph { brand_id: id, ..mm }
}

fn with_primary(mm: MegaMenuMorph, id: const u8[:], label: const u8[:]) -> MegaMenuMorph {
    MegaMenuMorph { primary_id: id, primary_label: label, ..mm }
}

fn with_compact_below(mm: MegaMenuMorph, px: f32) -> MegaMenuMorph {
    MegaMenuMorph { compact_below: max(200.0, px), ..mm }
}

fn mega_link(id: const u8[:], label: const u8[:], desc: const u8[:] = "") -> MegaMenuLink {
    MegaMenuLink { id: id, label: label, description: desc }
}

fn make_nav(id: const u8[:]) -> MegaMenuNavigate {
    var b: u8[..64] = [];
    let n = min(id.len, 64);
    if n > 0 { b.append(id[0..n]); }
    MegaMenuNavigate { fired: true, id: b }
}

fn panel_layout(group_count: i64, has_feature: bool, viewport: f32) -> f32, bool {
    let groups: f32 = group_count;
    let feat_w: f32 = if has_feature { FEATURE_WIDTH } else { 0.0 };
    let cols: f32 = groups + (if has_feature { 1.0 } else { 0.0 });
    let fixed = feat_w + max(0.0, cols - 1.0) * COLUMN_GAP + PANEL_PADDING * 2.0 + 2.0;
    let width = min(max(0.0, viewport - 16.0), max(320.0, groups * GROUP_WIDTH + fixed));
    let horizontal = cols > 1.0 && width >= groups * GROUP_MIN_WIDTH + fixed;
    return width, horizontal;
}

fn panel_left(anchor: f32, width: f32, viewport: f32) -> f32 {
    kui_ui::clampf(anchor - width * 0.5, 8.0, max(8.0, viewport - width - 8.0))
}

fn feature_background(p: kui::Paint) -> kgpui::Hsla {
    if kui::theme_global().mode == kui::ThemeMode.Dark { p.tray } else { p.stage }
}

fn section_has_menu(sec: MegaMenuSection) -> bool {
    sec.group_count > 0 || sec.feature_idx >= 0
}

// Gliding triangular pointer caret (exact port of mega_menu_morph.rs)
fn build_caret_canvas(ui: kui_ui::Ui&, fill_c: kgpui::Hsla, rim_c: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kui_ui::point(0.0, 7.0));
    pb.line_to(kui_ui::point(6.0, 0.0));
    pb.line_to(kui_ui::point(12.0, 7.0));
    pb.close();
    pb.fill_into(dl, fill_c);

    pb.reset();
    pb.move_to(kui_ui::point(0.0, 7.0));
    pb.line_to(kui_ui::point(6.0, 0.0));
    pb.line_to(kui_ui::point(12.0, 7.0));
    pb.stroke_into(dl, 1.0, rim_c, true);

    kui_ui::canvas_el(ui, 12.0, 7.0, dl.vertices)
}

fn render_link_row(ui: kui_ui::Ui&, eid: u64, link: MegaMenuLink, p: kui::Paint, radius: f32, compact_row: bool = false) -> kui_ui::El {
    if compact_row {
        return kui_ui::div(ui)
            .id_u64(eid)
            .role(kgpui::Role.Button)
            .aria_label(link.label)
            .tab_index(0)
            .w_full()
            .h(38.0)
            .px_pad(16.0)
            .flex_row()
            .items_center()
            .rounded(radius)
            .hover_bg(p.ink.opacity(0.045))
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(kui_ui::text_el(ui, link.label).text_size(14.0).line_height(19.6).font_medium().text_color(p.ink));
    }
    var col = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(link.label)
        .tab_index(0)
        .w_full()
        .px_pad(12.0)
        .py_pad(9.0)
        .flex_col()
        .gap(2.0)
        .rounded(radius)
        .hover_bg(p.ink.opacity(0.045))
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(kui_ui::text_el(ui, link.label).text_size(14.0).line_height(19.6).font_medium().text_color(p.ink));
    if link.description.len > 0 {
        col = col.child(kui_ui::text_el(ui, link.description).text_size(12.0).line_height(20.0).text_color(p.faint));
    }
    col
}

fn render_feature_card(ui: kui_ui::Ui&, eid: u64, feat: MegaMenuFeature, p: kui::Paint, radius: f32, fixed_w: bool) -> kui_ui::El {
    let feat_bg = feature_background(p);
    var card = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(feat.title)
        .tab_index(0)
        .p(14.0)
        .flex_col()
        .gap(4.0)
        .rounded(radius)
        .bg(feat_bg)
        .hover_bg(feat_bg.blend(p.ink.opacity(0.05)))
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(kui_ui::text_el(ui, feat.title).text_size(14.0).font_medium().text_color(p.ink));
    if feat.description.len > 0 {
        card = card.child(kui_ui::text_el(ui, feat.description).text_size(12.0).line_height(17.0).text_color(p.secondary));
    }
    if feat.action.len > 0 {
        card = card.child(
            kui_ui::div(ui).pt(8.0).flex_row().items_center().gap(4.0)
                .child(kui_ui::text_el(ui, feat.action).text_size(12.0).font_medium().text_color(p.ink).whitespace_nowrap())
                .child(kui::glyph_icon(ui, kui::Glyph.Arrow, 12.0, p.ink))
        );
    }
    if fixed_w { card = card.w(FEATURE_WIDTH).flex_none(); } else { card = card.w_full(); }
    card
}

fn heading_to_panel(start: kgpui::Point, now_pt: kgpui::Point, panel_b: kui_ui::Bounds) -> bool {
    if now_pt.y <= start.y || panel_b.origin.y <= start.y || panel_b.size.width <= 0.0 {
        return false;
    }
    let t = kui_ui::clamp01((now_pt.y - start.y) / (panel_b.origin.y - start.y));
    let left_x = start.x + (panel_b.origin.x - start.x) * t - 8.0;
    let right_x = start.x + (panel_b.right() - start.x) * t + 8.0;
    now_pt.x >= left_x && now_pt.x <= right_x
}

fn open_section_state(mm: MegaMenuMorph&, idx: i64, was_closed: bool, rm: bool) {
    if idx < 0 { return; }
    if mm.open == idx { return; }
    mm.hover_pending_sec = -1;
    mm.close_pending = false;
    if was_closed {
        mm.just_opened = true;
        mm.previous = idx;
    } else {
        mm.previous = mm.open;
        mm.panel_dir = if idx < mm.open { -1.0 } else { 1.0 };
        mm.switch_clock.restart(rm);
    }
    mm.open = idx;
}

fn close_section_state(mm: MegaMenuMorph&) {
    if mm.open >= 0 { mm.previous = mm.open; }
    mm.open = -1;
    mm.hover_pending_sec = -1;
    mm.close_pending = false;
}

fn render_section_content(
    ui: kui_ui::Ui&,
    base: u64,
    sec_idx: i64,
    sections: const MegaMenuSection[:],
    groups: const MegaMenuGroup[:],
    links: const MegaMenuLink[:],
    features: const MegaMenuFeature[:],
    is_horiz: bool,
    p: kui::Paint,
    radius: f32,
) -> kui_ui::El {
    let sec = sections[sec_idx];
    var panel_body = kui_ui::div(ui)
        .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "sec-body"), sec_idx))
        .w_full()
        .p(PANEL_PADDING)
        .gap(COLUMN_GAP);
    if is_horiz { panel_body = panel_body.flex_row().items_start(); }
    else { panel_body = panel_body.flex_col(); }

    var gi: i64 = 0;
    while gi < sec.group_count {
        let g_idx = sec.group_start + gi;
        if g_idx >= 0 && g_idx < groups.len {
            let grp = groups[g_idx];
            var col = kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(3.0);
            if grp.title.len > 0 {
                col = col.child(
                    kui_ui::text_el(ui, grp.title).px_pad(12.0).pt(4.0).pb(2.0).text_size(12.0).text_color(p.faint)
                );
            }
            var li: i64 = 0;
            while li < grp.link_count {
                let l_idx = grp.link_start + li;
                if l_idx >= 0 && l_idx < links.len {
                    let lnk = links[l_idx];
                    let lid = kui_ui::eid_child(base, str("lnk-", lnk.id));
                    col = col.child(render_link_row(ui, lid, lnk, p, radius, false));
                }
                li += 1;
            }
            panel_body = panel_body.child(col);
        }
        gi += 1;
    }

    if sec.feature_idx >= 0 && sec.feature_idx < features.len {
        let feat = features[sec.feature_idx];
        let fid = kui_ui::eid_child(base, str("lnk-", feat.id));
        panel_body = panel_body.child(render_feature_card(ui, fid, feat, p, radius, is_horiz));
    }

    panel_body
}

fn collect_section_link_eids(
    base: u64,
    sec: MegaMenuSection,
    groups: const MegaMenuGroup[:],
    links: const MegaMenuLink[:],
    features: const MegaMenuFeature[:],
) -> u64[>..] {
    var out: u64[>..] = [];
    var gi: i64 = 0;
    while gi < sec.group_count {
        let g_idx = sec.group_start + gi;
        if g_idx >= 0 && g_idx < groups.len {
            let grp = groups[g_idx];
            var li: i64 = 0;
            while li < grp.link_count {
                let l_idx = grp.link_start + li;
                if l_idx >= 0 && l_idx < links.len {
                    out.push(kui_ui::eid_child(base, str("lnk-", links[l_idx].id)));
                }
                li += 1;
            }
        }
        gi += 1;
    }
    if sec.feature_idx >= 0 && sec.feature_idx < features.len {
        out.push(kui_ui::eid_child(base, str("lnk-", features[sec.feature_idx].id)));
    }
    out
}

fn render(
    mm: MegaMenuMorph&,
    ui: kui_ui::Ui&,
    sections: const MegaMenuSection[:],
    groups: const MegaMenuGroup[:],
    links: const MegaMenuLink[:],
    features: const MegaMenuFeature[:],
) -> kui_ui::El, MegaMenuNavigate {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now_s = kui_ui::now_secs();

    let base = kui_ui::eid_hash(mm.id_str);
    let anim_eid = kui_ui::eid_child(base, "morph-anim");
    let pos_eid = kui_ui::eid_child(base, "morph-pos");
    let brand_eid = kui_ui::eid_child(base, "mega-brand");
    let primary_eid = kui_ui::eid_child(base, "mega-primary");
    let toggle_eid = kui_ui::eid_child(base, "mega-toggle");
    let bar_eid = kui_ui::eid_child(base, "mega-bar");
    let panel_eid = kui_ui::eid_child(base, "mega-panel");
    let sheet_eid = kui_ui::eid_child(base, "mega-sheet");

    var nav = MegaMenuNavigate {};

    // Measure natural horizontal bar width for smart compact breakpoint
    let brand_w = kui::label_advance(mm.brand, 16.0) + 40.0;
    var sec_sum: f32 = 0.0;
    var si: i64 = 0;
    while si < sections.len {
        sec_sum += kui::label_advance(sections[si].label, 14.0) + 34.0;
        si += 1;
    }
    let pri_w = if mm.primary_label.len > 0 { kui::label_advance(mm.primary_label, 14.0) + 30.0 } else { 0.0 };
    let natural_bar_w = brand_w + sec_sum + pri_w + 48.0;
    let root_b = ui.bounds_of(base);
    let avail_w = if root_b.size.width > 40.0 { root_b.size.width } else { min(720.0, max(280.0, ui.viewport_w - 32.0)) };
    let compact = avail_w < max(natural_bar_w, mm.compact_below);

    // Measure previously rendered section heights
    while mm.measured_heights.len < sections.len && mm.measured_heights.len < 8 {
        mm.measured_heights.push(0.0);
    }
    si = 0;
    while si < sections.len && si < mm.measured_heights.len {
        let sb = ui.bounds_of(kui_ui::eid_index(kui_ui::eid_child(base, "sec-body"), si));
        if sb.size.height > 20.0 { mm.measured_heights[si] = sb.size.height; }
        si += 1;
    }

    // Current presence to know if opening from closed
    var cur_pres: f32 = if mm.open >= 0 { 1.0 } else { 0.0 };
    {
        let ast .= ui.state_of(anim_eid);
        if ast.initialized {
            let pv, _ = ast.hover_slide.value(rm);
            cur_pres = kui_ui::clamp01(pv);
        }
    }
    let was_closed = mm.open < 0 && cur_pres <= 0.001;

    // Click outside open desktop panel or mobile sheet closes
    let bar_b = ui.bounds_of(bar_eid);
    let panel_b = ui.bounds_of(panel_eid);
    let sheet_b = ui.bounds_of(sheet_eid);
    if !compact && mm.open >= 0 && bar_b.size.width > 1.0 && panel_b.size.width > 1.0 {
        if ui.mouse_down_outside2(bar_b, panel_b) {
            mm.close_section_state();
        }
    } else if compact && mm.compact_open && bar_b.size.width > 1.0 && sheet_b.size.width > 1.0 {
        if ui.mouse_down_outside2(bar_b, sheet_b) {
            mm.compact_open = false;
            mm.close_section_state();
        }
    }

    // Bar clicks
    if ui.was_clicked(brand_eid) {
        nav = make_nav(mm.brand_id);
        mm.close_section_state();
        mm.compact_open = false;
    }
    if mm.primary_label.len > 0 && ui.was_clicked(primary_eid) {
        nav = make_nav(mm.primary_id);
        mm.close_section_state();
        mm.compact_open = false;
    }
    if compact && ui.was_clicked(toggle_eid) {
        mm.compact_open = !mm.compact_open;
        if !mm.compact_open { mm.close_section_state(); }
    }

    // Section trigger clicks (desktop & mobile)
    si = 0;
    while si < sections.len {
        let tid = kui_ui::eid_child(base, str("sec-", si));
        let mtid = kui_ui::eid_child(base, str("msec-", si));
        if ui.was_clicked(tid) || ui.was_clicked(mtid) {
            if !section_has_menu(sections[si]) {
                nav = make_nav(sections[si].id);
                mm.close_section_state();
                mm.compact_open = false;
            } else if mm.open == si {
                mm.close_section_state();
            } else {
                mm.open_section_state(si, was_closed, rm);
            }
        }
        si += 1;
    }

    // Panel / sheet link & feature clicks
    var li: i64 = 0;
    while li < links.len {
        let lid = kui_ui::eid_child(base, str("lnk-", links[li].id));
        if ui.was_clicked(lid) {
            nav = make_nav(links[li].id);
            mm.close_section_state();
            mm.compact_open = false;
            break;
        }
        li += 1;
    }
    var fi: i64 = 0;
    while fi < features.len {
        let fid = kui_ui::eid_child(base, str("lnk-", features[fi].id));
        if ui.was_clicked(fid) {
            nav = make_nav(features[fi].id);
            mm.close_section_state();
            mm.compact_open = false;
            break;
        }
        fi += 1;
    }

    // Desktop hover intent + safe triangle + scheduled close (240ms)
    if !compact {
        var hovered_sec: i64 = -1;
        si = 0;
        while si < sections.len {
            let tid = kui_ui::eid_child(base, str("sec-", si));
            if ui.is_hovered(tid) && section_has_menu(sections[si]) {
                hovered_sec = si;
                break;
            }
            si += 1;
        }
        let panel_hov = panel_b.size.width > 1.0 && panel_b.contains(ui.mouse_pos);
        if hovered_sec >= 0 {
            mm.close_pending = false;
            if hovered_sec != mm.open {
                if mm.open >= 0 && !heading_to_panel(mm.prev_mouse, ui.mouse_pos, panel_b) {
                    mm.open_section_state(hovered_sec, false, rm);
                } else if mm.hover_pending_sec != hovered_sec {
                    mm.hover_pending_sec = hovered_sec;
                    mm.hover_scheduled_at = now_s;
                    mm.hover_delay_s = if mm.open >= 0 { 0.18 } else { 0.09 };
                    ui.request_animation_frame();
                } else if now_s - mm.hover_scheduled_at >= mm.hover_delay_s {
                    mm.open_section_state(hovered_sec, was_closed, rm);
                } else {
                    ui.request_animation_frame();
                }
            }
        } else if panel_hov {
            mm.hover_pending_sec = -1;
            mm.close_pending = false;
        } else {
            mm.hover_pending_sec = -1;
            // Check if any trigger or link has keyboard focus
            var any_kb_focus = false;
            if ui.focus_visible {
                si = 0;
                while si < sections.len {
                    if ui.is_focused(kui_ui::eid_child(base, str("sec-", si))) { any_kb_focus = true; break; }
                    si += 1;
                }
                if !any_kb_focus && mm.open >= 0 && mm.open < sections.len {
                    let leids = collect_section_link_eids(base, sections[mm.open], groups, links, features);
                    var lk: i64 = 0;
                    while lk < leids.len {
                        if ui.is_focused(leids[lk]) { any_kb_focus = true; break; }
                        lk += 1;
                    }
                }
            }
            if mm.open >= 0 && !any_kb_focus && ui.has_mouse_move() {
                if !mm.close_pending {
                    mm.close_pending = true;
                    mm.close_scheduled_at = now_s;
                    ui.request_animation_frame();
                } else if now_s - mm.close_scheduled_at >= 0.24 {
                    mm.close_section_state();
                } else {
                    ui.request_animation_frame();
                }
            } else if mm.close_pending && mm.open >= 0 && !any_kb_focus {
                if now_s - mm.close_scheduled_at >= 0.24 {
                    mm.close_section_state();
                } else {
                    ui.request_animation_frame();
                }
            }
        }
        if ui.has_mouse_move() {
            mm.prev_mouse = ui.mouse_pos;
        }
    }

    // Full keyboard navigation across triggers & open panel links + Escape focus restoration
    var ki: i64 = 0;
    while ki < ui.events.len {
        let kev = ui.events[ki];
        if kev.kind == kui_ui::UiEventKind.KeyDown {
            let k = ui.event_key_name(kev);
            if k == "Escape" {
                let restore_sec = mm.open;
                mm.close_section_state();
                if compact && mm.compact_open {
                    mm.compact_open = false;
                    ui.set_focus(toggle_eid, true);
                } else if restore_sec >= 0 && restore_sec < sections.len {
                    ui.set_focus(kui_ui::eid_child(base, str("sec-", restore_sec)), true);
                }
            } else if !compact && sections.len > 0 {
                // Check if focused on a trigger
                var foc_trig: i64 = -1;
                si = 0;
                while si < sections.len {
                    if ui.is_focused(kui_ui::eid_child(base, str("sec-", si))) { foc_trig = si; break; }
                    si += 1;
                }
                if foc_trig >= 0 {
                    var next_t: i64 = -1;
                    if k == "Left" { next_t = (foc_trig + sections.len - 1) % sections.len; }
                    else if k == "Right" { next_t = (foc_trig + 1) % sections.len; }
                    else if k == "Home" { next_t = 0; }
                    else if k == "End" { next_t = sections.len - 1; }
                    else if k == "Down" && section_has_menu(sections[foc_trig]) {
                        mm.open_section_state(foc_trig, was_closed, rm);
                        let leids = collect_section_link_eids(base, sections[foc_trig], groups, links, features);
                        if leids.len > 0 { ui.set_focus(leids[0], true); }
                    }
                    if next_t >= 0 {
                        ui.set_focus(kui_ui::eid_child(base, str("sec-", next_t)), true);
                        if mm.open >= 0 {
                            if section_has_menu(sections[next_t]) { mm.open_section_state(next_t, false, rm); }
                            else { mm.close_section_state(); }
                        }
                    }
                } else if mm.open >= 0 && mm.open < sections.len {
                    // Check if focused on a link inside open panel
                    let leids = collect_section_link_eids(base, sections[mm.open], groups, links, features);
                    var foc_l: i64 = -1;
                    var lk: i64 = 0;
                    while lk < leids.len {
                        if ui.is_focused(leids[lk]) { foc_l = lk; break; }
                        lk += 1;
                    }
                    if foc_l >= 0 {
                        if k == "Down" {
                            ui.set_focus(leids[min(leids.len - 1, foc_l + 1)], true);
                        } else if k == "Up" {
                            if foc_l == 0 {
                                ui.set_focus(kui_ui::eid_child(base, str("sec-", mm.open)), true);
                            } else {
                                ui.set_focus(leids[foc_l - 1], true);
                            }
                        } else if k == "Left" || k == "Right" {
                            let next_s = if k == "Left" { (mm.open + sections.len - 1) % sections.len } else { (mm.open + 1) % sections.len };
                            if section_has_menu(sections[next_s]) {
                                mm.open_section_state(next_s, false, rm);
                                let next_leids = collect_section_link_eids(base, sections[next_s], groups, links, features);
                                if next_leids.len > 0 { ui.set_focus(next_leids[0], true); }
                                else { ui.set_focus(kui_ui::eid_child(base, str("sec-", next_s)), true); }
                            } else {
                                mm.close_section_state();
                                ui.set_focus(kui_ui::eid_child(base, str("sec-", next_s)), true);
                            }
                        }
                    }
                }
            }
        }
        ki += 1;
    }

    // Animate presence, panel width/height, panel left, gliding caret, and section crossfade
    let active_sec = if mm.open >= 0 { mm.open } else { mm.previous };
    var pres_val: f32 = if mm.open >= 0 { 1.0 } else { 0.0 };
    var target_w: f32 = 340.0;
    var target_h: f32 = 188.0;
    var is_horiz = true;
    var anchor_x: f32 = avail_w * 0.42;

    if active_sec >= 0 && active_sec < sections.len && section_has_menu(sections[active_sec]) {
        let sec = sections[active_sec];
        let tw, hz = panel_layout(sec.group_count, sec.feature_idx >= 0, avail_w);
        target_w = tw;
        is_horiz = hz;
        if active_sec < mm.measured_heights.len && mm.measured_heights[active_sec] > 20.0 {
            target_h = clamp(mm.measured_heights[active_sec], 64.0, 320.0);
        } else {
            target_h = if sec.group_count >= 2 { if hz { 248.0 } else { 310.0 } } else { 188.0 };
        }
        let trig_b = ui.bounds_of(kui_ui::eid_child(base, str("sec-", active_sec)));
        if trig_b.size.width > 1.0 && root_b.size.width > 1.0 {
            anchor_x = (trig_b.origin.x - root_b.origin.x) + trig_b.size.width * 0.5;
        } else {
            anchor_x = avail_w * (0.35 + 0.14 * active_sec);
        }
    }
    let target_left = panel_left(anchor_x, target_w, avail_w);

    var cur_w: f32 = target_w;
    var cur_h: f32 = target_h;
    var cur_left: f32 = target_left;
    var cur_caret: f32 = anchor_x;
    var anim_active = false;
    {
        let ast .= ui.state_of(anim_eid);
        if !ast.initialized || mm.just_opened {
            let was_uninit = !ast.initialized;
            ast.initialized = true;
            if was_uninit { ast.hover_slide.reset(pres_val); }
            ast.primary_slide.reset(target_w);
            ast.secondary_slide.reset(target_h);
        }
        ast.hover_slide.duration(if mm.open >= 0 { 1.0 } else { 0.0 }, if mm.open >= 0 { 0.24 } else { 0.18 }, rm);
        if mm.open >= 0 {
            ast.primary_slide.duration(target_w, 0.25, rm);
            ast.secondary_slide.duration(target_h, 0.25, rm);
        }
        let pv, pa = ast.hover_slide.value(rm);
        let wv, wa = ast.primary_slide.value(rm);
        let hv, ha = ast.secondary_slide.value(rm);
        pres_val = kui_ui::clamp01(pv);
        cur_w = min(max(0.0, avail_w - 16.0), max(220.0, wv));
        cur_h = clamp(hv, 64.0, 320.0);
        if pa || wa || ha { anim_active = true; }
    }
    {
        let pst .= ui.state_of(pos_eid);
        if !pst.initialized || mm.just_opened {
            pst.initialized = true;
            pst.primary_slide.reset(target_left);
            pst.secondary_slide.reset(anchor_x);
            mm.just_opened = false;
        } else if mm.open >= 0 {
            pst.primary_slide.duration(target_left, 0.25, rm);
            pst.secondary_slide.duration(anchor_x, 0.25, rm);
        }
        let lv, la = pst.primary_slide.value(rm);
        let cv, ca = pst.secondary_slide.value(rm);
        cur_left = kui_ui::clampf(lv, 8.0, max(8.0, avail_w - cur_w - 8.0));
        cur_caret = cv;
        if la || ca { anim_active = true; }
    }
    let sw_age, sw_act = mm.switch_clock.time(0.24, rm);
    let sw_phase = if sw_act { kui_ui::ease(sw_age / 0.24) } else { 1.0 };
    if sw_act { anim_active = true; }
    if anim_active && !rm { ui.request_animation_frame(); }

    // Top Navigation Bar (60px)
    var bar = kui_ui::div(ui)
        .id_u64(bar_eid)
        .w_full()
        .h(60.0)
        .pl(16.0)
        .pr(12.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(12.0)
        .border_b_1()
        .border_color(p.line)
        .bg(p.panel)
        .rounded_tl(radius)
        .rounded_tr(radius)
        .child(
            kui_ui::div(ui)
                .id_u64(brand_eid)
                .role(kgpui::Role.Button)
                .aria_label(mm.brand)
                .tab_index(0)
                .mr(8.0)
                .py_pad(6.0)
                .px_pad(4.0)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(8.0)
                .rounded(radius)
                .hover_bg(p.hover)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui::kense_mark(ui, 18.0, p.panel.l < 0.5))
                .child(kui_ui::text_el(ui, mm.brand).text_size(16.0).font_medium().text_color(p.ink).whitespace_nowrap())
        );

    var right_group = kui_ui::div(ui).flex_row().items_center().gap(6.0);
    if mm.primary_label.len > 0 {
        right_group = right_group.child(
            kui_ui::div(ui)
                .id_u64(primary_eid)
                .role(kgpui::Role.Button)
                .aria_label(mm.primary_label)
                .tab_index(0)
                .h(if compact { 36.0 } else { 34.0 })
                .px_pad(if compact { 14.0 } else { 12.0 })
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .rounded(radius)
                .bg(p.bright)
                .hover_bg(kui::primary_hover(p, 0.12))
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, mm.primary_label).text_size(14.0).font_medium().text_color(p.inverse).whitespace_nowrap())
        );
    }

    if compact {
        let toggle_lbl = if mm.compact_open { kui::tr(ui, "Close menu", "关闭菜单") } else { kui::tr(ui, "Open menu", "打开菜单") };
        right_group = right_group.child(
            kui_ui::div(ui)
                .id_u64(toggle_eid)
                .role(kgpui::Role.Button)
                .aria_label(toggle_lbl)
                .expanded(mm.compact_open)
                .tab_index(0)
                .size(36.0)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .rounded(radius)
                .hover_bg(p.hover)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui::glyph_icon(ui, if mm.compact_open { kui::Glyph.Close } else { kui::Glyph.Menu }, 16.0, p.ink))
        );
        bar = bar.child(right_group);
    } else {
        var triggers = kui_ui::div(ui).flex_row().items_center().gap(2.0);
        si = 0;
        while si < sections.len {
            let sec = sections[si];
            let has_menu = section_has_menu(sec);
            let is_open = mm.open == si;
            let tid = kui_ui::eid_child(base, str("sec-", si));
            var tb = kui_ui::div(ui)
                .id_u64(tid)
                .role(kgpui::Role.Button)
                .aria_label(sec.label)
                .expanded(is_open)
                .tab_index(0)
                .h(36.0)
                .pl(12.0)
                .pr(if has_menu { 9.0 } else { 12.0 })
                .flex_none()
                .flex_row()
                .items_center()
                .gap(4.0)
                .rounded_full()
                .bg(if is_open { p.ink.opacity(0.055) } else { kgpui::transparent_black() })
                .hover_bg(p.ink.opacity(0.055))
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, sec.label).text_size(14.0).font_medium().text_color(if is_open { p.ink } else { p.secondary }).whitespace_nowrap());
            if has_menu {
                tb = tb.child(kui::glyph_icon(ui, if is_open { kui::Glyph.Up } else { kui::Glyph.Down }, 13.0, if is_open { p.ink } else { p.secondary }));
            }
            triggers = triggers.child(tb);
            si += 1;
        }
        bar = bar.child(triggers).child(right_group);
    }

    var menu_root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Navigation)
        .aria_label(kui::tr(ui, "Main navigation", "主导航"))
        .relative()
        .w_full()
        .child(bar);

    // Compact mobile accordion sheet (floating overlay + includes feature cards!)
    if compact && mm.compact_open {
        var sheet = kui_ui::div(ui)
            .id_u64(sheet_eid)
            .overlay()
            .absolute()
            .top(60.0)
            .left(0.0)
            .w_full()
            .max_h(360.0)
            .overflow_y_scroll()
            .pt(6.0).px_pad(8.0).pb(12.0)
            .flex_col()
            .gap(4.0)
            .rounded_bl(radius)
            .rounded_br(radius)
            .bg(p.panel)
            .border_1()
            .border_color(p.line)
            .shadow_md();

        si = 0;
        while si < sections.len {
            let sec = sections[si];
            let has_ch = section_has_menu(sec);
            let is_o = mm.open == si;
            var row_b = kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, str("msec-", si)))
                .role(kgpui::Role.Button)
                .aria_label(sec.label)
                .expanded(is_o)
                .tab_index(0)
                .w_full()
                .h(48.0)
                .px_pad(8.0)
                .flex_row()
                .items_center()
                .justify_between()
                .rounded(radius)
                .hover_bg(p.hover)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, sec.label).text_size(16.0).font_medium().text_color(p.ink));
            if has_ch {
                row_b = row_b.child(kui::glyph_icon(ui, if is_o { kui::Glyph.Up } else { kui::Glyph.Down }, 14.0, p.secondary));
            }
            sheet = sheet.child(row_b);
            if is_o {
                var gi: i64 = 0;
                while gi < sec.group_count {
                    let g_idx = sec.group_start + gi;
                    if g_idx >= 0 && g_idx < groups.len {
                        let grp = groups[g_idx];
                        if grp.title.len > 0 {
                            sheet = sheet.child(kui_ui::text_el(ui, grp.title).px_pad(16.0).pt(4.0).text_size(12.0).text_color(p.faint));
                        }
                        var li2: i64 = 0;
                        while li2 < grp.link_count {
                            let l_idx = grp.link_start + li2;
                            if l_idx >= 0 && l_idx < links.len {
                                let lnk = links[l_idx];
                                sheet = sheet.child(render_link_row(ui, kui_ui::eid_child(base, str("lnk-", lnk.id)), lnk, p, radius, true));
                            }
                            li2 += 1;
                        }
                    }
                    gi += 1;
                }
                if sec.feature_idx >= 0 && sec.feature_idx < features.len {
                    let feat = features[sec.feature_idx];
                    sheet = sheet.child(
                        kui_ui::div(ui).px_pad(8.0).pt(6.0)
                            .child(render_feature_card(ui, kui_ui::eid_child(base, str("lnk-", feat.id)), feat, p, radius, false))
                    );
                }
            }
            si += 1;
        }
        menu_root = menu_root.child(sheet);
    }

    // Desktop floating morphing mega panel (.overlay()!) + crossfade + scrollable body + gliding caret
    if !compact && pres_val > 0.01 && active_sec >= 0 && active_sec < sections.len && section_has_menu(sections[active_sec]) {
        let cur_body = render_section_content(ui, base, active_sec, sections, groups, links, features, is_horiz, p, radius);
        var stage_body = kui_ui::div(ui)
            .relative().w_full()
            .child(
                kui_ui::div(ui)
                    .relative()
                    .left((1.0 - sw_phase) * mm.panel_dir * 18.0)
                    .opacity(sw_phase)
                    .w_full()
                    .child(cur_body)
            );

        if sw_phase < 0.99 && mm.previous >= 0 && mm.previous < sections.len && mm.previous != active_sec && section_has_menu(sections[mm.previous]) {
            let _, prev_hz = panel_layout(sections[mm.previous].group_count, sections[mm.previous].feature_idx >= 0, avail_w);
            let prev_body = render_section_content(ui, base, mm.previous, sections, groups, links, features, prev_hz, p, radius);
            stage_body = stage_body.child(
                kui_ui::div(ui)
                    .absolute().top(0.0).left(-mm.panel_dir * 18.0 * sw_phase).w_full()
                    .opacity(1.0 - sw_phase)
                    .child(prev_body)
            );
        }

        let scroll_wrap = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(base, "mega-scroll"))
            .w_full().h(cur_h).overflow_y_scroll()
            .child(stage_body);

        let panel_sh = kui_ui::box_shadow(kgpui::black().opacity(if dark { 0.30 } else { 0.10 }), kui_ui::point(0.0, 10.0), 26.0);
        let caret_left = kui_ui::clampf(cur_caret, cur_left + 12.0, max(cur_left + 12.0, cur_left + cur_w - 12.0)) - 6.0;

        menu_root = menu_root
            .child(
                kui_ui::div(ui)
                    .id_u64(panel_eid)
                    .overlay()
                    .absolute()
                    .top(60.0)
                    .left(cur_left)
                    .w(cur_w)
                    .h(cur_h)
                    .overflow_hidden()
                    .rounded(radius)
                    .border_1()
                    .border_color(p.line)
                    .bg(p.panel)
                    .shadow(panel_sh)
                    .opacity(pres_val)
                    .child(scroll_wrap)
            )
            .child(
                kui_ui::div(ui)
                    .overlay()
                    .absolute()
                    .top(54.0)
                    .left(caret_left)
                    .w(12.0)
                    .h(7.0)
                    .child(build_caret_canvas(ui, p.panel.opacity(pres_val), p.line.opacity(pres_val)))
            );
    }

    return menu_root, nav;
}

var g_mega_demo: MegaMenuMorph = MegaMenuMorph { id_str: "mega-menu", .. };
var g_mega_dest: u8[..64] = [];

// Upstream extra_story/inputs.rs MegaExample exact demo built on the reusable MegaMenuMorph component
fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let sid = kui_ui::eid_hash("demo:mega-menu-morph");

    if ui.begin_demo("demo:mega-menu-morph", false) {
        g_mega_demo = new("mega-menu", "Kense").with_brand_id("brand").with_primary("start", "Start now");
        g_mega_dest.resize(0);
    }
    g_mega_demo.primary_label = kui::tr(ui, "Start now", "开始使用");

    let links: MegaMenuLink[8] = [
        mega_link("components", kui::tr(ui, "Components", "组件"), kui::tr(ui, "Explore the interface library", "探索界面组件库")),
        mega_link("themes", kui::tr(ui, "Themes", "主题"), kui::tr(ui, "Adapt colors and appearance", "调整颜色和外观")),
        mega_link("install", kui::tr(ui, "Installation", "安装"), kui::tr(ui, "Add KUI to a Rust project", "将 KUI 加入 Rust 项目")),
        mega_link("desktop", kui::tr(ui, "Desktop", "桌面"), kui::tr(ui, "Build native interfaces", "构建原生界面")),
        mega_link("web", kui::tr(ui, "Web", "网页"), kui::tr(ui, "Run KUI in the browser", "在浏览器运行 KUI")),
        mega_link("accessibility", kui::tr(ui, "Accessibility", "无障碍"), kui::tr(ui, "Support keyboard and focus", "支持键盘和焦点")),
        mega_link("docs", kui::tr(ui, "Documentation", "文档"), kui::tr(ui, "Start building with KUI", "开始使用 KUI 开发")),
        mega_link("examples", kui::tr(ui, "Examples", "示例"), kui::tr(ui, "See common patterns", "查看常用交互")),
    ];
    let groups: MegaMenuGroup[3] = [
        MegaMenuGroup { title: kui::tr(ui, "Build", "开发"), link_start: 0, link_count: 3 },
        MegaMenuGroup { title: kui::tr(ui, "Targets", "运行平台"), link_start: 3, link_count: 3 },
        MegaMenuGroup { title: kui::tr(ui, "Learn", "学习"), link_start: 6, link_count: 2 },
    ];
    let features: MegaMenuFeature[1] = [
        MegaMenuFeature {
            id: "updates",
            title: kui::tr(ui, "What's new", "最新动态"),
            description: kui::tr(ui, "See the latest improvements", "了解最新功能与改进"),
            action: kui::tr(ui, "Read updates", "查看更新"),
        },
    ];
    let sections: MegaMenuSection[3] = [
        MegaMenuSection { id: "products", label: kui::tr(ui, "Products", "产品"), group_start: 0, group_count: 2, feature_idx: 0 },
        MegaMenuSection { id: "resources", label: kui::tr(ui, "Resources", "资源"), group_start: 2, group_count: 1, feature_idx: -1 },
        MegaMenuSection { id: "about", label: kui::tr(ui, "About", "关于"), group_start: 0, group_count: 0, feature_idx: -1 },
    ];

    let menu_el, nav = g_mega_demo.render(ui, sections, groups, links, features);
    if nav.fired {
        g_mega_dest.resize(0);
        g_mega_dest.append(nav.id);
    }

    var status_buf: u8[>..] = [];
    if g_mega_dest.len == 0 {
        status_buf.append(kui::tr(ui, "Choose a destination from the navigation", "从导航中选择一个目的地"));
    } else {
        status_buf.append(kui::tr(ui, "Selected destination", "已选择目的地"));
        status_buf.append(": ");
        status_buf.append(g_mega_dest);
    }

    let stage_w = min(680.0, max(280.0, ui.viewport_w - 32.0));
    let narrow = stage_w < 400.0;
    let stage_h = min(520.0, max(380.0, ui.viewport_h - 32.0));
    let stage = kui_ui::div(ui)
        .relative()
        .w(stage_w)
        .min_h(if narrow { 420.0 } else { stage_h })
        .rounded(radius)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(108.0)
                .left(if narrow { 20.0 } else { 28.0 })
                .right(if narrow { 20.0 } else { 28.0 })
                .flex_col()
                .gap(12.0)
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Build native interfaces with KUI", "用 KUI 构建原生界面"))
                        .max_w(380.0)
                        .text_size(if narrow { 26.0 } else { 31.0 })
                        .line_height(if narrow { 31.0 } else { 36.0 })
                        .font_medium()
                        .text_color(p.ink)
                )
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "One toolkit for responsive desktop and web applications.", "一套工具，构建适应不同屏幕的桌面与网页应用。"))
                        .text_size(14.0)
                        .text_color(p.secondary)
                )
                .child(
                    kui_ui::text_el(ui, status_buf)
                        .id_u64(kui_ui::eid_child(sid, "mega-demo-destination"))
                        .role(kgpui::Role.Status)
                        .text_size(13.0)
                        .text_color(p.faint)
                )
        )
        .child(menu_el);

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .justify_center()
        .p(16.0)
        .child(stage)
}
