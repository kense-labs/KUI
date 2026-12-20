// MorphNav — Host-routed responsive navigation bar that morphs smoothly into section panels,
// live ranked combobox search, or compact density mode inside a single shared surface.
// Exact 1:1 pure-K source-to-source port of KUI registry/src/components/morph_nav.rs
// and apps/story/src/extra_story/morph_nav.rs.

namespace kui_morph_nav;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import engine.text;
import foundation.theme;
import primitives.control;
import primitives.editor;
import primitives.family;
import primitives.glyph;

let HOVER_OPEN_SECS: f64 = 0.060;
let HOVER_CLOSE_SECS: f64 = 0.180;
let PANEL_ANIM_SECS: f32 = 0.18;

enum MorphNavColumns {
    Automatic,
    One,
    Two,
}

struct MorphNavLink {
    id: u8[..40] = [],
    label: u8[..64] = [],
    description: u8[..96] = [],
    href: u8[..64] = [],
    icon: kui::Glyph = kui::Glyph.Folder,
    has_icon: bool = false,
}

struct FeatureArt {
    mark: kui::Glyph = kui::Glyph.Rocket,
    top_hex: u32 = 0xd1b8ee,
    bottom_hex: u32 = 0x7050ad,
}

struct MorphNavItem {
    id: u8[..32] = [],
    label: u8[..48] = [],
    href: u8[..64] = [],
    has_panel: bool = true,
    columns: MorphNavColumns = MorphNavColumns.Automatic,
    links: MorphNavLink[..8] = [],
    has_feature: bool = false,
    feature: MorphNavLink = MorphNavLink {},
    has_art: bool = false,
    art: FeatureArt = FeatureArt {},
    has_footer: bool = false,
    footer: MorphNavLink = MorphNavLink {},
}

struct MorphNavSearchItem {
    destination: MorphNavLink = MorphNavLink {},
    group: u8[..32] = [],
    section: u8[..32] = [],
    keywords: u8[..96] = [],
}

struct MorphNavNavigate {
    id: u8[..40] = [],
    label: u8[..64] = [],
    href: u8[..64] = [],
    section: u8[..32] = [],
}

enum PanelKind {
    None,
    Section,
    Menu,
    Search,
}

enum LinkStyle {
    Detailed,
    Compact,
    Feature,
    Footer,
}

struct MorphNav {
    initialized: bool = false,
    id: u8[..48] = [],
    label: u8[..48] = [],
    brand_label: u8[..32] = [],
    brand_id: u8[..32] = [],
    action_label: u8[..32] = [],
    action_id: u8[..32] = [],
    has_search: bool = true,
    collapse_below: f32 = 720.0,
    compact: bool = false,
    visible: bool = true,
    current_section: u8[..32] = [],

    items: MorphNavItem[..12] = [],
    search_items: MorphNavSearchItem[..32] = [],

    // Interactive state
    panel_kind: PanelKind = PanelKind.None,
    panel_sec: i64 = -1,
    prev_panel_kind: PanelKind = PanelKind.None,
    prev_panel_sec: i64 = -1,
    enter_side: f32 = 0.0,
    panel_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},

    // Hover intent timers
    hover_intent_sec: i64 = -1,
    hover_intent_since: f64 = 0.0,
    leave_pending: bool = false,
    leave_since: f64 = 0.0,

    // Search state
    search_editor: kui::Editor = kui::Editor { id: 0, .. },
    search_active: i64 = 0,
    last_query: u8[..128] = [],

    // Springs
    density_slide: kui_ui::Slide = kui_ui::Slide {},
    width_slide: kui_ui::Slide = kui_ui::Slide {},
    height_slide: kui_ui::Slide = kui_ui::Slide {},
    hi_x_slide: kui_ui::Slide = kui_ui::Slide {},
    hi_w_slide: kui_ui::Slide = kui_ui::Slide {},
    hi_a_slide: kui_ui::Slide = kui_ui::Slide {},
    slides_init: bool = false,
    hi_init: bool = false,

    // Events
    last_nav: MorphNavNavigate = MorphNavNavigate {},
    nav_count: i64 = 0,
}

fn s32(dst: u8[..32]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 32); while i < n { dst.push(s[i]); i += 1; } }
fn s40(dst: u8[..40]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 40); while i < n { dst.push(s[i]); i += 1; } }
fn s48(dst: u8[..48]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 48); while i < n { dst.push(s[i]); i += 1; } }
fn s64(dst: u8[..64]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 64); while i < n { dst.push(s[i]); i += 1; } }
fn s96(dst: u8[..96]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 96); while i < n { dst.push(s[i]); i += 1; } }
fn s128(dst: u8[..128]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 128); while i < n { dst.push(s[i]); i += 1; } }

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn nav_link(id: const u8[:], label: const u8[:], desc: const u8[:], icon: kui::Glyph, href: const u8[:] = "") -> MorphNavLink {
    var l = MorphNavLink { icon: icon, has_icon: true };
    s40(l.id, id);
    s64(l.label, label);
    s96(l.description, desc);
    if href.len > 0 { s64(l.href, href); } else { s64(l.href, str("/", id)); }
    l
}

fn make_search_item(dest: MorphNavLink, group: const u8[:], section: const u8[:], keywords: const u8[:] = "") -> MorphNavSearchItem {
    var si = MorphNavSearchItem { destination: dest };
    s32(si.group, group);
    s32(si.section, section);
    s96(si.keywords, keywords);
    si
}

fn lower_ascii(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn eq_ci(a: const u8[:], b: const u8[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        if lower_ascii(a[i]) != lower_ascii(b[i]) { return false; }
        i += 1;
    }
    true
}

fn starts_with_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len > hay.len { return false; }
    var i: i64 = 0;
    while i < needle.len {
        if lower_ascii(hay[i]) != lower_ascii(needle[i]) { return false; }
        i += 1;
    }
    true
}

fn contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    var i: i64 = 0;
    let lim = hay.len - needle.len;
    while i <= lim {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if lower_ascii(hay[i + j]) != lower_ascii(needle[j]) { ok = false; break; }
            j += 1;
        }
        if ok { return true; }
        i += 1;
    }
    false
}

fn trim_slice(s: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    var hi: i64 = s.len;
    while lo < hi && (s[lo] == ' ' || s[lo] == '\t') { lo += 1; }
    while hi > lo && (s[hi - 1] == ' ' || s[hi - 1] == '\t') { hi -= 1; }
    s[lo..hi]
}

// Ranked search scoring: 0 exact label, 1 starts_with label, 2 contains label, 3 desc/group/keywords, -1 no match.
fn score_search_item(it: const MorphNavSearchItem&, q: const u8[:]) -> i64 {
    if eq_ci(it.destination.label, q) { return 0; }
    if starts_with_ci(it.destination.label, q) { return 1; }
    if contains_ci(it.destination.label, q) { return 2; }
    if contains_ci(it.destination.description, q) || contains_ci(it.group, q) || contains_ci(it.keywords, q) {
        return 3;
    }
    -1
}

fn new_nav(id: const u8[:] = "morph-nav") -> MorphNav {
    var nav = MorphNav {
        initialized: true,
        has_search: true,
        collapse_below: 720.0,
        visible: true,
        search_editor: kui::editor_new(str(id, "-search-query"), kui::InputMode.Combobox, "Search"),
    };
    s48(nav.id, id);
    s48(nav.label, "Main navigation");
    s32(nav.brand_label, "KUI");
    s32(nav.brand_id, "brand");
    s32(nav.action_label, "Start free");
    s32(nav.action_id, "start-free");
    nav
}

fn set_current(nav: MorphNav&, section: const u8[:]) {
    s32(nav.current_section, section);
}

fn set_compact(nav: MorphNav&, compact: bool) {
    nav.compact = compact;
}

fn set_visible(nav: MorphNav&, visible: bool) {
    nav.visible = visible;
    if !visible {
        nav.panel_kind = PanelKind.None;
        nav.panel_sec = -1;
    }
}

fn emit_nav(nav: MorphNav&, id: const u8[:], label: const u8[:], href: const u8[:], section: const u8[:]) {
    var ev = MorphNavNavigate {};
    s40(ev.id, id);
    s64(ev.label, label);
    s64(ev.href, href);
    s32(ev.section, section);
    nav.last_nav = ev;
    nav.nav_count += 1;
    if section.len > 0 { s32(nav.current_section, section); }
}

fn set_panel(nav: MorphNav&, kind: PanelKind, sec: i64, rm: bool) {
    if nav.panel_kind == kind && nav.panel_sec == sec { return; }
    nav.prev_panel_kind = nav.panel_kind;
    nav.prev_panel_sec = nav.panel_sec;
    if nav.panel_kind == PanelKind.Section && kind == PanelKind.Section {
        nav.enter_side = if sec > nav.panel_sec { 1.0 } else if sec < nav.panel_sec { -1.0 } else { 0.0 };
    } else {
        nav.enter_side = 0.0;
    }
    nav.panel_kind = kind;
    nav.panel_sec = sec;
    nav.leave_pending = false;
    nav.hover_intent_sec = -1;
    nav.panel_clock.restart(rm);
}

fn render_feature_art(ui: kui_ui::Ui&, art: FeatureArt) -> kui_ui::El {
    let radius = kui::surface_radius();
    kui_ui::div(ui)
        .w_full()
        .h(84.0)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .rounded(radius)
        .bg_gradient(kui_ui::rgb(art.top_hex), kui_ui::rgb(art.bottom_hex), 2.30)
        .child(
            kui_ui::div(ui)
                .size(42.0)
                .flex_row()
                .items_center()
                .justify_center()
                .rounded(radius)
                .border_1()
                .border_color(kgpui::white().opacity(0.4))
                .bg(kgpui::white().opacity(0.16))
                .child(kui::glyph_icon(ui, art.mark, 23.0, kgpui::white()))
        )
}

fn render_panel_link(
    ui: kui_ui::Ui&,
    eid: u64,
    link: const MorphNavLink&,
    style: LinkStyle,
    has_art: bool,
    art: FeatureArt,
) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let is_detail = style == LinkStyle.Detailed || style == LinkStyle.Feature;
    let row_h: f32 = match style {
        .Detailed => 74.0,
        .Compact => 36.0,
        .Feature => 128.0,
        .Footer => 34.0,
    };

    var btn = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(link.label)
        .tab_index(0)
        .min_w(0.0)
        .min_h(row_h)
        .px_pad(12.0)
        .py_pad(if style == LinkStyle.Feature { 10.0 } else if style == LinkStyle.Detailed { 8.0 } else { 6.0 })
        .rounded(radius)
        .hover_bg(p.hover)
        .cursor_pointer()
        .focus_ring(p.focus);

    if style == LinkStyle.Feature {
        btn = btn.h_full().flex_col().items_stretch().gap(8.0).bg(p.hover);
        if has_art { btn = btn.child(render_feature_art(ui, art)); }
    } else {
        btn = btn.flex_row().items_center().justify_start().gap(10.0);
        if link.has_icon {
            btn = btn.child(kui::glyph_icon(ui, link.icon, 16.0, p.secondary));
        }
    }

    var text_col = kui_ui::div(ui)
        .flex_1()
        .min_w(0.0)
        .flex_col()
        .gap(2.0)
        .child(
            kui_ui::text_el(ui, link.label)
                .text_size(if style == LinkStyle.Footer { 12.5 } else { 14.0 })
                .font_medium()
                .text_color(if style == LinkStyle.Footer { p.secondary } else { p.ink })
                .truncate()
        );
    if is_detail && link.description.len > 0 {
        text_col = text_col.child(
            kui_ui::text_el(ui, link.description)
                .text_size(12.0)
                .line_height(16.5)
                .text_color(p.secondary)
        );
    }
    btn.child(text_col)
}

fn btn_act(ui: const kui_ui::Ui&, eid: u64) -> bool {
    ui.was_clicked(eid) || (ui.is_focused(eid) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")))
}

fn section_link_eid(sid: u64, sec_idx: i64, link_idx: i64) -> u64 {
    kui_ui::eid_child(sid, str("ln-", sec_idx, "-", link_idx))
}

fn section_link_count(it: const MorphNavItem&) -> i64 {
    var n = it.links.len;
    if it.has_feature { n += 1; }
    if it.has_footer { n += 1; }
    n
}

fn compute_search_results(nav: const MorphNav&, query_raw: const u8[:]) -> i64[..6] {
    var out: i64[..6] = [];
    let q = trim_slice(query_raw);
    if q.len == 0 {
        let lim = min(5, nav.search_items.len);
        var k: i64 = 0;
        while k < lim { out.push(k); k += 1; }
        return out;
    }
    var rank: i64 = 0;
    while rank <= 3 && out.len < 6 {
        var k: i64 = 0;
        while k < nav.search_items.len && out.len < 6 {
            if score_search_item(nav.search_items[k], q) == rank {
                out.push(k);
            }
            k += 1;
        }
        rank += 1;
    }
    out
}

fn estimate_panel_height(nav: const MorphNav&, kind: PanelKind, sec: i64, avail_w: f32, viewport_w: f32, res_len: i64) -> f32 {
    if kind == PanelKind.None { return 0.0; }
    if kind == PanelKind.Search {
        return 42.0 + (max(1, res_len) as f32) * 58.0 + 18.0;
    }
    if kind == PanelKind.Menu {
        var rows: i64 = 0;
        var i: i64 = 0;
        while i < nav.items.len {
            if nav.items[i].has_panel {
                rows += 1 + nav.items[i].links.len;
            } else {
                rows += 1;
            }
            i += 1;
        }
        let two_cols = viewport_w >= 420.0 && avail_w >= 400.0;
        let eff_rows = if two_cols { (rows + 1) / 2 } else { rows };
        return min(380.0, 24.0 + (eff_rows as f32) * 38.0);
    }
    if sec < 0 || sec >= nav.items.len { return 0.0; }
    let it = nav.items[sec];
    let allow_two = viewport_w >= 420.0 && avail_w >= 400.0 && it.columns != MorphNavColumns.One;
    let link_rows = if allow_two { (it.links.len + 1) / 2 } else { it.links.len };
    var h = 24.0 + (link_rows as f32) * 76.0;
    if it.has_feature && avail_w < 540.0 { h += 138.0; }
    if it.has_footer { h += 46.0; }
    h
}

fn render(nav: MorphNav&, ui: kui_ui::Ui&) -> kui_ui::El {
    if !nav.visible { return kui_ui::div(ui).w(0.0).h(0.0); }
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let rm = is_reduced(ui);
    let now = kui_ui::now_secs();
    let rtl = ui.rtl || kui::ui_direction() == kui::UiDirection.Rtl;

    let id_str: const u8[:] = if nav.id.len > 0 { nav.id } else { "morph-nav" };
    let sid = kui_ui::eid_hash(id_str);
    let surface_eid = kui_ui::eid_child(sid, "morph-nav-surface");
    let root_eid = kui_ui::eid_child(sid, "morph-nav-root");
    let brand_eid = kui_ui::eid_child(sid, "brand");
    let search_btn_eid = kui_ui::eid_child(sid, "search-btn");
    let search_close_eid = kui_ui::eid_child(sid, "search-close");
    let action_eid = kui_ui::eid_child(sid, "action");
    let menu_btn_eid = kui_ui::eid_child(sid, "mobile-menu");

    let measured_root_w = ui.bounds_of(root_eid).size.width;
    let vp_max = max(280.0, ui.viewport_w - 32.0);
    let avail_w = if measured_root_w > 1.0 { min(760.0, min(vp_max, measured_root_w)) } else { min(760.0, vp_max) };
    let narrow = avail_w < nav.collapse_below;

    // Outside-click closes open panel
    if nav.panel_kind != PanelKind.None && ui.mouse_down_outside(ui.bounds_of(surface_eid)) {
        set_panel(nav, PanelKind.None, -1, rm);
    }

    // Search editor (Combobox mode: handles Up/Down/Return/Escape cleanly)
    nav.search_editor.mode = kui::InputMode.Combobox;
    nav.search_editor.placeholder = kui::tr(ui, "Search KUI", "搜索 KUI");
    if nav.search_editor.id == 0 {
        nav.search_editor.id = kui_ui::eid_child(sid, "search-query");
    }
    let search_ev = if nav.panel_kind == PanelKind.Search {
        kui::edit_input(nav.search_editor, ui)
    } else {
        kui::EditEvent.None
    };

    let res_indices = if nav.panel_kind == PanelKind.Search {
        compute_search_results(nav, kui::text_value(nav.search_editor))
    } else {
        var empty: i64[..6] = [];
        empty
    };

    var search_key_consumed = false;
    if nav.panel_kind == PanelKind.Search {
        if search_ev == kui::EditEvent.Changed {
            nav.search_active = 0;
        } else if search_ev == kui::EditEvent.NavigateDown && res_indices.len > 0 {
            nav.search_active = (nav.search_active + 1) % res_indices.len;
        } else if search_ev == kui::EditEvent.NavigateUp && res_indices.len > 0 {
            nav.search_active = (nav.search_active + res_indices.len - 1) % res_indices.len;
        } else if search_ev == kui::EditEvent.Submitted && res_indices.len > 0 {
            let pick = max(0, min(res_indices.len - 1, nav.search_active));
            let sit = nav.search_items[res_indices[pick]];
            emit_nav(nav, sit.destination.id, sit.destination.label, sit.destination.href, sit.section);
            set_panel(nav, PanelKind.None, -1, rm);
            ui.set_focus(search_btn_eid, true);
            search_key_consumed = true;
        } else if search_ev == kui::EditEvent.Cancelled {
            set_panel(nav, PanelKind.None, -1, rm);
            ui.set_focus(search_btn_eid, true);
            search_key_consumed = true;
        }
        // Check click on search results
        var ri: i64 = 0;
        while ri < res_indices.len {
            let reid = kui_ui::eid_child(sid, str("sr-", ri));
            if ui.was_clicked(reid) {
                let sit = nav.search_items[res_indices[ri]];
                emit_nav(nav, sit.destination.id, sit.destination.label, sit.destination.href, sit.section);
                set_panel(nav, PanelKind.None, -1, rm);
                ui.set_focus(search_btn_eid, false);
                search_key_consumed = true;
                break;
            }
            ri += 1;
        }
    }

    // Brand / Action / Search / Menu button interactions
    if btn_act(ui, brand_eid) {
        emit_nav(nav, nav.brand_id, nav.brand_label, "/", "");
        nav.current_section.resize(0);
        set_panel(nav, PanelKind.None, -1, rm);
    }
    if nav.action_label.len > 0 && btn_act(ui, action_eid) {
        emit_nav(nav, nav.action_id, nav.action_label, str("/", nav.action_id), "");
        set_panel(nav, PanelKind.None, -1, rm);
    }
    if !search_key_consumed && nav.has_search && btn_act(ui, search_btn_eid) {
        kui::set_text(nav.search_editor, "");
        nav.search_active = 0;
        set_panel(nav, PanelKind.Search, -1, rm);
        ui.set_focus(nav.search_editor.id, true);
    }
    if !search_key_consumed && btn_act(ui, search_close_eid) {
        set_panel(nav, PanelKind.None, -1, rm);
        ui.set_focus(search_btn_eid, true);
    }
    if narrow && btn_act(ui, menu_btn_eid) {
        if nav.panel_kind == PanelKind.Menu {
            set_panel(nav, PanelKind.None, -1, rm);
            ui.set_focus(menu_btn_eid, true);
        } else {
            set_panel(nav, PanelKind.Menu, -1, rm);
            if nav.items.len > 0 {
                ui.set_focus(section_link_eid(sid, 0, 0), true);
            }
        }
    }

    // Top-bar trigger clicks, hover-intent (60ms open, 180ms close), and keyboard nav
    var hovered_tab: i64 = -1;
    var focused_trig: i64 = -1;
    var ti: i64 = 0;
    while ti < nav.items.len {
        let tid = kui_ui::eid_child(sid, str("trig-", ti));
        let tb = ui.bounds_of(tid);
        if ui.is_hovered(tid) || (tb.size.width > 0.0 && tb.contains(ui.mouse_pos)) {
            hovered_tab = ti;
        }
        if ui.is_focused(tid) { focused_trig = ti; }
        if !narrow && btn_act(ui, tid) {
            if !nav.items[ti].has_panel {
                emit_nav(nav, nav.items[ti].id, nav.items[ti].label, nav.items[ti].href, nav.items[ti].id);
                set_panel(nav, PanelKind.None, -1, rm);
            } else if nav.panel_kind == PanelKind.Section && nav.panel_sec == ti {
                set_panel(nav, PanelKind.None, -1, rm);
            } else {
                set_panel(nav, PanelKind.Section, ti, rm);
                if ui.click_from_keyboard || ui.is_focused(tid) {
                    if section_link_count(nav.items[ti]) > 0 {
                        ui.set_focus(section_link_eid(sid, ti, 0), true);
                    }
                }
            }
        }
        ti += 1;
    }

    // Hover-intent timer logic on desktop (60ms open delay, 180ms exit delay)
    let surf_b = ui.bounds_of(surface_eid);
    let over_surface = surf_b.size.width > 0.0 && surf_b.contains(ui.mouse_pos);
    if !narrow && nav.panel_kind != PanelKind.Search {
        if hovered_tab >= 0 && nav.items[hovered_tab].has_panel {
            nav.leave_pending = false;
            if !(nav.panel_kind == PanelKind.Section && nav.panel_sec == hovered_tab) {
                if nav.hover_intent_sec != hovered_tab {
                    nav.hover_intent_sec = hovered_tab;
                    nav.hover_intent_since = now;
                }
                if (now - nav.hover_intent_since) >= HOVER_OPEN_SECS {
                    set_panel(nav, PanelKind.Section, hovered_tab, rm);
                } else {
                    ui.request_animation_frame();
                }
            }
        } else {
            nav.hover_intent_sec = -1;
            if nav.panel_kind == PanelKind.Section && !over_surface {
                if !nav.leave_pending {
                    nav.leave_pending = true;
                    nav.leave_since = now;
                }
                if (now - nav.leave_since) >= HOVER_CLOSE_SECS {
                    set_panel(nav, PanelKind.None, -1, rm);
                } else {
                    ui.request_animation_frame();
                }
            } else if over_surface {
                nav.leave_pending = false;
            }
        }
    }

    // Keyboard navigation on triggers & inside open Section / Menu panels
    let key_prev = if rtl { "Right" } else { "Left" };
    let key_next = if rtl { "Left" } else { "Right" };
    if focused_trig >= 0 && !narrow && nav.items.len > 0 {
        if ui.key_pressed_named(key_next) {
            let nxt = (focused_trig + 1) % nav.items.len;
            ui.set_focus(kui_ui::eid_child(sid, str("trig-", nxt)), true);
            if nav.panel_kind == PanelKind.Section && nav.items[nxt].has_panel {
                set_panel(nav, PanelKind.Section, nxt, rm);
            }
        } else if ui.key_pressed_named(key_prev) {
            let nxt = (focused_trig + nav.items.len - 1) % nav.items.len;
            ui.set_focus(kui_ui::eid_child(sid, str("trig-", nxt)), true);
            if nav.panel_kind == PanelKind.Section && nav.items[nxt].has_panel {
                set_panel(nav, PanelKind.Section, nxt, rm);
            }
        } else if ui.key_pressed_named("Home") {
            ui.set_focus(kui_ui::eid_child(sid, "trig-0"), true);
        } else if ui.key_pressed_named("End") {
            ui.set_focus(kui_ui::eid_child(sid, str("trig-", nav.items.len - 1)), true);
        } else if ui.key_pressed_named("Down") && nav.items[focused_trig].has_panel {
            set_panel(nav, PanelKind.Section, focused_trig, rm);
            if section_link_count(nav.items[focused_trig]) > 0 {
                ui.set_focus(section_link_eid(sid, focused_trig, 0), true);
            }
        }
    }

    // Panel link clicks & keyboard navigation inside Section or Menu
    if nav.panel_kind == PanelKind.Section && nav.panel_sec >= 0 && nav.panel_sec < nav.items.len {
        let sec = nav.panel_sec;
        let it = nav.items[sec];
        let total_l = section_link_count(it);
        var focused_li: i64 = -1;
        var li: i64 = 0;
        while li < total_l {
            let leid = section_link_eid(sid, sec, li);
            if ui.is_focused(leid) { focused_li = li; }
            if btn_act(ui, leid) {
                if li < it.links.len {
                    let lk = it.links[li];
                    emit_nav(nav, lk.id, lk.label, lk.href, it.id);
                } else if it.has_feature && li == it.links.len {
                    emit_nav(nav, it.feature.id, it.feature.label, it.feature.href, it.id);
                } else if it.has_footer {
                    emit_nav(nav, it.footer.id, it.footer.label, it.footer.href, it.id);
                }
                set_panel(nav, PanelKind.None, -1, rm);
                ui.set_focus(kui_ui::eid_child(sid, str("trig-", sec)), true);
                break;
            }
            li += 1;
        }
        if focused_li >= 0 {
            if ui.key_pressed_named("Down") && total_l > 0 {
                ui.set_focus(section_link_eid(sid, sec, (focused_li + 1) % total_l), true);
            } else if ui.key_pressed_named("Up") {
                if focused_li == 0 {
                    ui.set_focus(kui_ui::eid_child(sid, str("trig-", sec)), true);
                } else {
                    ui.set_focus(section_link_eid(sid, sec, focused_li - 1), true);
                }
            }
        }
        if ui.key_pressed_named("Escape") {
            set_panel(nav, PanelKind.None, -1, rm);
            ui.set_focus(kui_ui::eid_child(sid, str("trig-", sec)), true);
        }
    } else if nav.panel_kind == PanelKind.Menu {
        // Build flat list of focusable eids in mobile menu
        var flat_eids: u64[>..] = [];
        var si: i64 = 0;
        while si < nav.items.len {
            let it = nav.items[si];
            if it.has_panel {
                var li: i64 = 0;
                while li < it.links.len {
                    let leid = section_link_eid(sid, si, li);
                    flat_eids.push(leid);
                    if btn_act(ui, leid) {
                        let lk = it.links[li];
                        emit_nav(nav, lk.id, lk.label, lk.href, it.id);
                        set_panel(nav, PanelKind.None, -1, rm);
                        ui.set_focus(menu_btn_eid, true);
                    }
                    li += 1;
                }
            } else {
                let leid = section_link_eid(sid, si, 0);
                flat_eids.push(leid);
                if btn_act(ui, leid) {
                    emit_nav(nav, it.id, it.label, it.href, it.id);
                    set_panel(nav, PanelKind.None, -1, rm);
                    ui.set_focus(menu_btn_eid, true);
                }
            }
            si += 1;
        }
        var cur_f: i64 = -1;
        var fi: i64 = 0;
        while fi < flat_eids.len {
            if ui.is_focused(flat_eids[fi]) { cur_f = fi; break; }
            fi += 1;
        }
        if cur_f >= 0 && flat_eids.len > 0 {
            if ui.key_pressed_named("Down") {
                ui.set_focus(flat_eids[(cur_f + 1) % flat_eids.len], true);
            } else if ui.key_pressed_named("Up") {
                if cur_f == 0 { ui.set_focus(menu_btn_eid, true); }
                else { ui.set_focus(flat_eids[cur_f - 1], true); }
            }
        }
        if ui.key_pressed_named("Escape") {
            set_panel(nav, PanelKind.None, -1, rm);
            ui.set_focus(menu_btn_eid, true);
        }
    }

    // Geometry & springs
    var anim_active = false;
    let target_density: f32 = if nav.compact { 1.0 } else { 0.0 };
    if !nav.slides_init {
        nav.density_slide.reset(target_density);
    } else {
        nav.density_slide.duration(target_density, 0.22, rm);
    }
    let dv, da = nav.density_slide.value(rm);
    let density = kui_ui::clamp01(dv);
    if da { anim_active = true; }

    let item_h = 36.0 - 4.0 * density;
    let bar_h = 56.0 - 10.0 * density;
    let btn_px = 13.0 - 3.0 * density;

    // Dynamic top_width from actual triggers
    var t_widths: f32[>..] = [];
    var t_lefts: f32[>..] = [];
    var triggers_total_w: f32 = 0.0;
    var wi: i64 = 0;
    while wi < nav.items.len {
        let lw = ceil(kui_ui::measure_text_width(nav.items[wi].label, 14.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium));
        let tw = lw + btn_px * 2.0 + (if nav.items[wi].has_panel { 18.0 } else { 0.0 });
        t_lefts.push(triggers_total_w);
        t_widths.push(tw);
        triggers_total_w += tw + 2.0;
        wi += 1;
    }
    let brand_text_w = ceil(kui_ui::measure_text_width(nav.brand_label, 14.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.SemiBold)) * (1.0 - density);
    let act_w = if nav.action_label.len > 0 { ceil(kui_ui::measure_text_width(nav.action_label, 14.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium)) + 28.0 } else { 0.0 };
    let closed_w = if narrow {
        min(avail_w, max(240.0, 150.0 + act_w + (if nav.has_search { item_h } else { 0.0 })))
    } else {
        min(avail_w, max(320.0, 52.0 + brand_text_w + triggers_total_w + (if nav.has_search { item_h + 6.0 } else { 0.0 }) + act_w + 18.0))
    };

    let goal_w = if nav.panel_kind != PanelKind.None { avail_w } else { closed_w };
    let goal_h = estimate_panel_height(nav, nav.panel_kind, nav.panel_sec, avail_w, ui.viewport_w, res_indices.len);

    if !nav.slides_init {
        nav.slides_init = true;
        nav.width_slide.reset(goal_w);
        nav.height_slide.reset(goal_h);
    } else {
        nav.width_slide.duration(goal_w, 0.27, rm);
        nav.height_slide.duration(goal_h, if goal_h > nav.height_slide.to { 0.27 } else { 0.22 }, rm);
    }
    let sw, swa = nav.width_slide.value(rm);
    let sh, sha = nav.height_slide.value(rm);
    let shell_w = min(avail_w, max(220.0, sw));
    let panel_h = max(0.0, sh);
    if swa || sha { anim_active = true; }

    let page_age, p_act = nav.panel_clock.time(PANEL_ANIM_SECS, rm);
    if p_act { anim_active = true; }
    let enter_t = if p_act { kui_ui::ease(page_age / PANEL_ANIM_SECS) } else { 1.0 };
    let enter_dx = nav.enter_side * 16.0 * (1.0 - enter_t) * (if rtl { -1.0 } else { 1.0 });

    // Top bar
    var bar_el = kui_ui::div(ui).w_full().h(bar_h - 2.0).px_pad(8.0).flex_row().items_center().justify_center().gap(4.0);
    if nav.panel_kind == PanelKind.Search {
        let ed_el = kui_ui::div(ui).id_u64(nav.search_editor.id)
            .role(kgpui::Role.ComboBox).aria_label(nav.search_editor.placeholder).tab_index(0)
            .flex_1().min_w(0.0).h(item_h).px_pad(6.0).flex().items_center().cursor_text()
            .child(kui::input_line(ui, nav.search_editor, nav.search_editor.placeholder, 14.0, 20.0, p.ink, p.faint, p.accent.for_mode(kui::theme_global().mode).opacity(0.24)));
        bar_el = kui_ui::div(ui).w_full().h(bar_h - 2.0).px_pad(12.0).flex_row().items_center().gap(10.0)
            .child(kui::glyph_icon(ui, kui::Glyph.Search, 18.0, p.secondary))
            .child(ed_el)
            .child(
                kui_ui::div(ui).id_u64(search_close_eid)
                    .role(kgpui::Role.Button).aria_label(kui::tr(ui, "Close search", "关闭搜索")).tab_index(0)
                    .size(item_h).flex_none().flex_row().items_center().justify_center()
                    .rounded(radius).hover_bg(p.hover).focus_ring(p.focus).cursor_pointer()
                    .child(kui::glyph_icon(ui, kui::Glyph.Close, 16.0, p.ink))
            );
    } else {
        // Brand button with smooth sliding label width
        var brand_btn = kui_ui::div(ui).id_u64(brand_eid)
            .role(kgpui::Role.Button).aria_label(nav.brand_label).tab_index(0)
            .h(item_h).px_pad(6.0).flex_none().flex_row().items_center().gap(6.0 * (1.0 - density))
            .rounded(radius).hover_bg(p.hover).focus_ring(p.focus).cursor_pointer()
            .child(kui::glyph_icon(ui, kui::Glyph.FolderKanban, 19.0, p.ink));
        if !narrow && brand_text_w > 0.5 {
            brand_btn = brand_btn.child(
                kui_ui::div(ui).w(brand_text_w).overflow_hidden().opacity(1.0 - density)
                    .child(kui_ui::text_el(ui, nav.brand_label).text_size(14.0).font_semibold().text_color(p.ink).whitespace_nowrap())
            );
        }
        bar_el = bar_el.child(brand_btn);

        if narrow {
            let menu_lbl = kui::tr(ui, "Menu", "菜单");
            bar_el = bar_el.child(
                kui_ui::div(ui).id_u64(menu_btn_eid)
                    .role(kgpui::Role.Button).aria_label(menu_lbl).expanded(nav.panel_kind == PanelKind.Menu).tab_index(0)
                    .h(item_h).px_pad(btn_px).flex_none().flex_row().items_center().gap(5.0)
                    .rounded(radius).bg(if nav.panel_kind == PanelKind.Menu { p.hover } else { kgpui::transparent_black() })
                    .hover_bg(p.hover).focus_ring(p.focus).cursor_pointer()
                    .child(kui_ui::text_el(ui, menu_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
                    .child(kui::glyph_icon(ui, kui::Glyph.Down, 13.0, p.secondary))
            );
        } else {
            var cur_sec_idx: i64 = -1;
            var ci: i64 = 0;
            while ci < nav.items.len {
                if nav.current_section.len > 0 && nav.items[ci].id == nav.current_section { cur_sec_idx = ci; break; }
                ci += 1;
            }
            let hi_target: i64 = if hovered_tab >= 0 { hovered_tab }
                else if nav.panel_kind == PanelKind.Section { nav.panel_sec }
                else { cur_sec_idx };

            if !nav.hi_init {
                nav.hi_init = true;
                nav.hi_x_slide.reset(if hi_target >= 0 && hi_target < t_lefts.len { t_lefts[hi_target] } else { 0.0 });
                nav.hi_w_slide.reset(if hi_target >= 0 && hi_target < t_widths.len { t_widths[hi_target] } else { 72.0 });
                nav.hi_a_slide.reset(if hi_target >= 0 { 1.0 } else { 0.0 });
            } else {
                if hi_target >= 0 && hi_target < t_lefts.len {
                    nav.hi_x_slide.duration(t_lefts[hi_target], 0.24, rm);
                    nav.hi_w_slide.duration(t_widths[hi_target], 0.24, rm);
                }
                nav.hi_a_slide.duration(if hi_target >= 0 { 1.0 } else { 0.0 }, 0.12, rm);
            }
            let hi_x, xa = nav.hi_x_slide.value(rm);
            let hi_w, wa = nav.hi_w_slide.value(rm);
            let hi_a_raw, aa = nav.hi_a_slide.value(rm);
            let hi_a = kui_ui::clamp01(hi_a_raw);
            if xa || wa || aa { anim_active = true; }

            var tabs_row = kui_ui::div(ui).relative().flex_none().flex_row().items_center().gap(2.0);
            if hi_a > 0.005 {
                tabs_row = tabs_row.child(
                    kui_ui::div(ui).absolute().top(0.0).left(hi_x).w(hi_w).h(item_h)
                        .rounded(radius).bg(p.hover).opacity(hi_a)
                );
            }
            var i: i64 = 0;
            while i < nav.items.len {
                let tid = kui_ui::eid_child(sid, str("trig-", i));
                let is_open = nav.panel_kind == PanelKind.Section && nav.panel_sec == i;
                var tb = kui_ui::div(ui).id_u64(tid)
                    .role(kgpui::Role.Button).aria_label(nav.items[i].label).expanded(is_open).tab_index(0)
                    .relative().w(t_widths[i]).h(item_h).flex_none()
                    .flex_row().items_center().justify_center().gap(5.0)
                    .rounded(radius).cursor_pointer().focus_ring(p.focus)
                    .child(kui_ui::text_el(ui, nav.items[i].label).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap());
                if nav.items[i].has_panel {
                    tb = tb.child(kui::glyph_icon(ui, kui::Glyph.Down, 13.0, p.secondary));
                }
                tabs_row = tabs_row.child(tb);
                i += 1;
            }
            bar_el = bar_el.child(tabs_row);
        }

        if nav.has_search {
            bar_el = bar_el.child(
                kui_ui::div(ui).id_u64(search_btn_eid)
                    .role(kgpui::Role.Button).aria_label(kui::tr(ui, "Search", "搜索")).tab_index(0)
                    .size(item_h).flex_none().flex_row().items_center().justify_center()
                    .rounded(radius).hover_bg(p.hover).cursor_pointer().focus_ring(p.focus)
                    .child(kui::glyph_icon(ui, kui::Glyph.Search, 17.0, p.ink))
            );
        }

        if nav.action_label.len > 0 {
            bar_el = bar_el.child(
                kui_ui::div(ui).id_u64(action_eid)
                    .role(kgpui::Role.Button).aria_label(nav.action_label).tab_index(0)
                    .h(item_h).px_pad(14.0).flex_none().flex_row().items_center().justify_center()
                    .rounded(radius).bg(p.bright).hover_bg(kui::primary_hover(p, 0.12))
                    .cursor_pointer().focus_ring(p.focus)
                    .child(kui_ui::text_el(ui, nav.action_label).text_size(14.0).font_medium().text_color(p.inverse).whitespace_nowrap())
            );
        }
    }

    let shell_sh = kui_ui::box_shadow(kgpui::black().opacity(0.10), kui_ui::point(0.0, 3.0), 12.0);
    var shell = kui_ui::div(ui).id_u64(surface_eid)
        .relative().w(shell_w).flex_col().rounded(radius)
        .border_1().border_color(p.line).bg(p.panel.opacity(0.88)).shadow(shell_sh)
        .child(bar_el);

    let show_kind = if nav.panel_kind != PanelKind.None { nav.panel_kind } else { nav.prev_panel_kind };
    let show_sec = if nav.panel_kind != PanelKind.None { nav.panel_sec } else { nav.prev_panel_sec };
    if panel_h > 1.0 && show_kind != PanelKind.None {
        var body = kui_ui::div(ui).w_full().px_pad(14.0).pt(6.0).pb(12.0).flex_col().gap(8.0)
            .relative().left(enter_dx).opacity(enter_t);

        if show_kind == PanelKind.Section && show_sec >= 0 && show_sec < nav.items.len {
            let it = nav.items[show_sec];
            let two_cols = ui.viewport_w >= 420.0 && avail_w >= 400.0 && it.columns != MorphNavColumns.One;
            var links_area = kui_ui::div(ui).flex_1().min_w(0.0);
            if two_cols {
                var left_col = kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(2.0);
                var right_col = kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(2.0);
                var li: i64 = 0;
                while li < it.links.len {
                    let le = render_panel_link(ui, section_link_eid(sid, show_sec, li), it.links[li], LinkStyle.Detailed, false, it.art);
                    if (li % 2) == 0 { left_col = left_col.child(le); } else { right_col = right_col.child(le); }
                    li += 1;
                }
                links_area = links_area.flex_row().items_start().gap(6.0).child(left_col).child(right_col);
            } else {
                var single_col = kui_ui::div(ui).w_full().flex_col().gap(2.0);
                var li: i64 = 0;
                while li < it.links.len {
                    single_col = single_col.child(render_panel_link(ui, section_link_eid(sid, show_sec, li), it.links[li], LinkStyle.Detailed, false, it.art));
                    li += 1;
                }
                links_area = links_area.flex_col().child(single_col);
            }

            if it.has_feature {
                let feat_el = render_panel_link(ui, section_link_eid(sid, show_sec, it.links.len), it.feature, LinkStyle.Feature, it.has_art, it.art);
                if avail_w >= 540.0 {
                    body = body.child(
                        kui_ui::div(ui).w_full().flex_row().items_stretch().gap(8.0)
                            .child(links_area)
                            .child(kui_ui::div(ui).w(avail_w * 0.30).flex_none().child(feat_el))
                    );
                } else {
                    body = body.child(links_area).child(kui_ui::div(ui).w_full().child(feat_el));
                }
            } else {
                body = body.child(links_area);
            }

            if it.has_footer {
                let foot_idx = it.links.len + (if it.has_feature { 1 } else { 0 });
                body = body.child(
                    kui_ui::div(ui).w_full().pt(4.0).border_t_1().border_color(p.line)
                        .child(render_panel_link(ui, section_link_eid(sid, show_sec, foot_idx), it.footer, LinkStyle.Footer, false, it.art))
                );
            }
        } else if show_kind == PanelKind.Menu {
            // Mobile Menu exposes ALL sections and direct links (never omitting Solutions/Pricing!)
            let two_cols = ui.viewport_w >= 420.0 && avail_w >= 400.0;
            var col0 = kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(6.0);
            var col1 = kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(6.0);
            var si: i64 = 0;
            while si < nav.items.len {
                let it = nav.items[si];
                var grp = kui_ui::div(ui).w_full().flex_col().gap(2.0);
                if it.has_panel {
                    grp = grp.child(kui_ui::text_el(ui, it.label).px_pad(12.0).text_size(11.5).text_color(p.secondary));
                    var li: i64 = 0;
                    while li < it.links.len {
                        grp = grp.child(render_panel_link(ui, section_link_eid(sid, si, li), it.links[li], LinkStyle.Compact, false, it.art));
                        li += 1;
                    }
                } else {
                    var direct_lk = MorphNavLink { id: it.id, label: it.label, href: it.href, has_icon: false };
                    grp = grp.child(render_panel_link(ui, section_link_eid(sid, si, 0), direct_lk, LinkStyle.Compact, false, it.art));
                }
                if !two_cols || (si % 2) == 0 { col0 = col0.child(grp); } else { col1 = col1.child(grp); }
                si += 1;
            }
            if two_cols {
                body = body.child(kui_ui::div(ui).w_full().flex_row().items_start().gap(8.0).child(col0).child(col1));
            } else {
                body = body.child(col0);
            }
        } else if show_kind == PanelKind.Search {
            let hdr = if nav.search_editor.value.len == 0 { kui::tr(ui, "Suggested", "建议") } else { kui::tr(ui, "Results", "搜索结果") };
            var res_list = kui_ui::div(ui).w_full().max_w(560.0).flex_col().gap(4.0)
                .child(kui_ui::text_el(ui, hdr).id("morph-nav-results-label").role(kgpui::Role.Status)
                    .px_pad(12.0).text_size(12.0).text_color(p.secondary));
            if res_indices.len == 0 {
                res_list = res_list.child(
                    kui_ui::text_el(ui, kui::tr(ui, "No matches", "没有匹配项")).p(12.0).text_size(13.0).text_color(p.secondary)
                );
            } else {
                let act_i = max(0, min(res_indices.len - 1, nav.search_active));
                var ri: i64 = 0;
                while ri < res_indices.len {
                    let sit = nav.search_items[res_indices[ri]];
                    let reid = kui_ui::eid_child(sid, str("sr-", ri));
                    let is_act = ri == act_i;
                    res_list = res_list.child(
                        kui_ui::div(ui).id_u64(reid)
                            .role(kgpui::Role.ListBoxOption).aria_label(sit.destination.label).selected(is_act)
                            .w_full().h(54.0).px_pad(12.0).flex_row().items_center().gap(10.0)
                            .rounded(radius).bg(if is_act { p.hover } else { kgpui::transparent_black() })
                            .hover_bg(p.hover).cursor_pointer()
                            .child(kui::glyph_icon(ui, sit.destination.icon, 16.0, p.secondary))
                            .child(
                                kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(1.0)
                                    .child(kui_ui::text_el(ui, sit.destination.label).text_size(14.0).font_medium().text_color(p.ink).truncate())
                                    .child(kui_ui::text_el(ui, sit.destination.description).text_size(12.0).text_color(p.secondary).truncate())
                            )
                            .child(kui_ui::text_el(ui, sit.group).flex_none().text_size(12.0).text_color(p.secondary).whitespace_nowrap())
                    );
                    ri += 1;
                }
            }
            body = body.items_center().child(res_list);
        }

        shell = shell.child(
            kui_ui::div(ui).w_full().h(panel_h).overflow_y_scroll().child(body)
        );
    }

    if anim_active { ui.request_animation_frame(); }

    kui_ui::div(ui).id_u64(root_eid).role(kgpui::Role.Navigation).aria_label(nav.label)
        .w_full().max_w(760.0).flex_col().items_center()
        .child(shell)
}

fn build_demo_nav(ui: const kui_ui::Ui&) -> MorphNav {
    var nav = new_nav("demo-morph-nav");
    s48(nav.label, "KUI");
    s32(nav.brand_label, "KUI");
    s32(nav.action_label, kui::tr(ui, "Start free", "免费开始"));

    let prod_lbl = kui::tr(ui, "Product", "产品");
    let sol_lbl = kui::tr(ui, "Solutions", "解决方案");
    let res_lbl = kui::tr(ui, "Resources", "资源");
    let pri_lbl = kui::tr(ui, "Pricing", "定价");

    var prod = MorphNavItem { has_panel: true, columns: MorphNavColumns.Two, has_feature: true, has_art: true, has_footer: true };
    s32(prod.id, "product"); s48(prod.label, prod_lbl);
    prod.links.push(nav_link("planning", kui::tr(ui, "Planning", "规划"), kui::tr(ui, "Roadmaps, cycles, and dependencies", "路线图、迭代和依赖关系"), kui::Glyph.FolderKanban, "/planning"));
    prod.links.push(nav_link("docs", kui::tr(ui, "Docs", "文档"), kui::tr(ui, "Specs that stay in sync with the work", "与工作进度同步的规格"), kui::Glyph.FileText, "/docs"));
    prod.links.push(nav_link("insights", kui::tr(ui, "Insights", "洞察"), kui::tr(ui, "Cycle time and throughput by team", "按团队查看交付周期和产出"), kui::Glyph.Monitor, "/insights"));
    prod.links.push(nav_link("automations", kui::tr(ui, "Automations", "自动化"), kui::tr(ui, "Rules that triage, assign, and remind", "自动分流、分派和提醒"), kui::Glyph.Settings, "/automations"));
    prod.links.push(nav_link("integrations", kui::tr(ui, "Integrations", "集成"), kui::tr(ui, "GitHub, Slack, Figma, and 60 more", "GitHub、Slack、Figma 等集成"), kui::Glyph.Link, "/integrations"));
    prod.links.push(nav_link("security", kui::tr(ui, "Security", "安全"), kui::tr(ui, "SSO, audit logs, and data residency", "单点登录、审计日志和数据驻留"), kui::Glyph.Lock, "/security"));
    prod.feature = nav_link("launch", kui::tr(ui, "A clearer release plan", "清晰的发布计划"), kui::tr(ui, "Plan, write, and ship from one place", "在一个地方完成规划、协作和交付"), kui::Glyph.Rocket, "/launch");
    prod.art = FeatureArt { mark: kui::Glyph.Rocket, top_hex: 0xd1b8ee, bottom_hex: 0x7050ad };
    prod.footer = nav_link("automation-schedule", kui::tr(ui, "Automations can now run on a schedule", "自动化现已支持定时运行"), "", kui::Glyph.Arrow, "/automations/schedule");

    var sol = MorphNavItem { has_panel: true, columns: MorphNavColumns.Two };
    s32(sol.id, "solutions"); s48(sol.label, sol_lbl);
    sol.links.push(nav_link("engineering", kui::tr(ui, "Engineering", "工程研发"), kui::tr(ui, "A clear view of what's shipping", "随时了解即将交付的工作"), kui::Glyph.Settings, "/solutions/engineering"));
    sol.links.push(nav_link("design", kui::tr(ui, "Product design", "产品设计"), kui::tr(ui, "Connect research to delivery", "从研究衔接到交付"), kui::Glyph.Bulb, "/solutions/design"));
    sol.links.push(nav_link("operations", kui::tr(ui, "Operations", "运营"), kui::tr(ui, "Keep recurring work on track", "持续跟进例行工作"), kui::Glyph.Folder, "/solutions/operations"));
    sol.links.push(nav_link("startups", kui::tr(ui, "Startups", "初创团队"), kui::tr(ui, "Plan and ship as one team", "和团队一起规划与交付"), kui::Glyph.Rocket, "/solutions/startups"));

    var res = MorphNavItem { has_panel: true, columns: MorphNavColumns.Two, has_feature: true, has_art: true };
    s32(res.id, "resources"); s48(res.label, res_lbl);
    res.links.push(nav_link("documentation", kui::tr(ui, "Documentation", "开发文档"), kui::tr(ui, "Guides and API reference", "使用指南和接口参考"), kui::Glyph.Book, "/documentation"));
    res.links.push(nav_link("changelog", kui::tr(ui, "Changelog", "更新日志"), kui::tr(ui, "What shipped this week", "本周发布的功能"), kui::Glyph.FileText, "/changelog"));
    res.links.push(nav_link("community", kui::tr(ui, "Community", "社区"), kui::tr(ui, "Meet other teams and share notes", "和其他团队交流心得"), kui::Glyph.User, "/community"));
    res.links.push(nav_link("help", kui::tr(ui, "Help center", "帮助中心"), kui::tr(ui, "Answers from our support team", "来自支持团队的解答"), kui::Glyph.HelpCircle, "/help"));
    res.feature = nav_link("planning-guide", kui::tr(ui, "A calm planning week", "从容的规划周"), kui::tr(ui, "Guide · 12 min read", "指南 · 阅读约 12 分钟"), kui::Glyph.Book, "/guide/planning");
    res.art = FeatureArt { mark: kui::Glyph.Book, top_hex: 0xaacbdd, bottom_hex: 0x53698a };

    var pri = MorphNavItem { has_panel: false };
    s32(pri.id, "pricing"); s48(pri.label, pri_lbl); s64(pri.href, "/pricing");

    nav.items.resize(4, MorphNavItem {});
    nav.items[0] = prod;
    nav.items[1] = sol;
    nav.items[2] = res;
    nav.items[3] = pri;

    let pricing_link = nav_link("pricing", pri_lbl, kui::tr(ui, "Free, Team and Enterprise", "免费版、团队版和企业版"), kui::Glyph.Wallet, "/pricing");
    let company_lbl = kui::tr(ui, "Company", "公司");
    nav.search_items.resize(15, MorphNavSearchItem {});
    nav.search_items[0] = make_search_item(prod.links[0], prod_lbl, "product", "roadmap cycle");
    nav.search_items[1] = make_search_item(prod.links[3], prod_lbl, "product", "rules workflow");
    nav.search_items[2] = make_search_item(pricing_link, company_lbl, "pricing", "billing plans");
    nav.search_items[3] = make_search_item(res.links[0], res_lbl, "resources", "api reference");
    nav.search_items[4] = make_search_item(res.links[1], res_lbl, "resources", "releases updates");
    nav.search_items[5] = make_search_item(prod.links[1], prod_lbl, "product", "specs wiki");
    nav.search_items[6] = make_search_item(prod.links[2], prod_lbl, "product", "metrics analytics");
    nav.search_items[7] = make_search_item(prod.links[4], prod_lbl, "product", "github slack figma");
    nav.search_items[8] = make_search_item(prod.links[5], prod_lbl, "product", "sso audit compliance");
    nav.search_items[9] = make_search_item(sol.links[0], sol_lbl, "solutions", "developers");
    nav.search_items[10] = make_search_item(sol.links[1], sol_lbl, "solutions", "ux ui");
    nav.search_items[11] = make_search_item(sol.links[2], sol_lbl, "solutions", "ops");
    nav.search_items[12] = make_search_item(sol.links[3], sol_lbl, "solutions", "founders");
    nav.search_items[13] = make_search_item(res.links[2], res_lbl, "resources", "forum");
    nav.search_items[14] = make_search_item(res.links[3], res_lbl, "resources", "support");
    nav
}

var preview_states: MorphNav[>..] = [];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let _slot_idx = ui.preview_slot;
    while preview_states.len <= _slot_idx { preview_states.push(MorphNav {}); }
    let nav .= preview_states[_slot_idx];
    if kui_ui::begin_demo(ui, "demo:morph_nav:session", true) || !nav.initialized {
        nav = build_demo_nav(ui);
    }

    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let full_mode_eid = kui_ui::eid_hash("morph-nav-mode-full");
    let compact_mode_eid = kui_ui::eid_hash("morph-nav-mode-compact");
    if ui.was_clicked(full_mode_eid) { set_compact(nav, false); }
    if ui.was_clicked(compact_mode_eid) { set_compact(nav, true); }

    let nav_el = render(nav, ui);

    var caption_buf: u8[>..] = [];
    if nav.nav_count == 0 {
        caption_buf.append(kui::tr(ui, "Hover a section or press search", "悬停查看栏目，或打开搜索"));
    } else {
        caption_buf.append(kui::tr(ui, "Selected", "已选择"));
        caption_buf.append(" ");
        caption_buf.append(nav.last_nav.label);
    }

    let density_ctrl = kui_ui::div(ui)
        .role(kgpui::Role.Group).aria_label(kui::tr(ui, "Bar size", "导航栏大小"))
        .h(40.0).p(3.0).flex_row().items_center().gap(2.0)
        .rounded(radius).border_1().border_color(p.line).bg(p.stage)
        .child(
            kui_ui::div(ui).id_u64(full_mode_eid)
                .role(kgpui::Role.Button).aria_label(kui::tr(ui, "Full", "完整")).selected(!nav.compact).tab_index(0)
                .h(32.0).px_pad(14.0).flex_row().items_center().rounded(max(4.0, radius - 2.0))
                .bg(if !nav.compact { p.panel } else { kgpui::transparent_black() })
                .hover_bg(if !nav.compact { p.panel } else { p.hover }).cursor_pointer()
                .child(kui_ui::text_el(ui, kui::tr(ui, "Full", "完整")).text_size(13.0).font_medium().text_color(if !nav.compact { p.ink } else { p.secondary }).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui).id_u64(compact_mode_eid)
                .role(kgpui::Role.Button).aria_label(kui::tr(ui, "Compact", "紧凑")).selected(nav.compact).tab_index(0)
                .h(32.0).px_pad(14.0).flex_row().items_center().rounded(max(4.0, radius - 2.0))
                .bg(if nav.compact { p.panel } else { kgpui::transparent_black() })
                .hover_bg(if nav.compact { p.panel } else { p.hover }).cursor_pointer()
                .child(kui_ui::text_el(ui, kui::tr(ui, "Compact", "紧凑")).text_size(13.0).font_medium().text_color(if nav.compact { p.ink } else { p.secondary }).whitespace_nowrap())
        );

    kui_ui::div(ui)
        .size_full().flex_col().items_center().justify_between().px_pad(16.0).py_pad(24.0)
        .child(nav_el)
        .child(
            kui_ui::div(ui).flex_col().items_center().gap(10.0)
                .child(kui_ui::text_el(ui, caption_buf).text_size(12.5).text_color(p.secondary))
                .child(density_ctrl)
        )
}
