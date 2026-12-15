// Tabs — Peer views with a sliding selection highlight, horizontal overflow scroll,
// arbitrary/stateful tab bodies, keyboard roving focus, and directional panel transitions.
// Exact 1:1 pure-K port of KUI registry/src/components/tabs.rs
// and apps/story/src/family_story/workspace.rs.

namespace kui_tabs;

import std;
import math;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

struct TabPage {
    value: const u8[:],
    label: const u8[:],
    body: const u8[:] = "",
    disabled: bool = false,
    body_idx: i32 = -1,
}

struct TabChanged {
    value: const u8[:] = "",
    index: i64 = -1,
    changed: bool = false,
}

struct Tabs {
    id_str: const u8[:],
    name: const u8[:],
    selected: i64 = 0,
    previous: i64 = -1,
    reveal_selection: bool = true,
    left: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    width: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    height: kui_ui::Slide = kui_ui::Slide {},
    measured: f32 = 0.0,
    motion: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    scroll_x: f32 = 0.0,
    bar_width: f32 = 0.0,
}

fn tab_page(
    value: const u8[:],
    label: const u8[:],
    body: const u8[:] = "",
    disabled: bool = false,
) -> TabPage {
    TabPage {
        value: value,
        label: label,
        body: body,
        disabled: disabled,
        body_idx: -1,
    }
}

fn with_body(page: TabPage, el: kui_ui::El) -> TabPage {
    TabPage { body_idx: el.idx, ..page }
}

fn with_disabled(page: TabPage, disabled: bool = true) -> TabPage {
    TabPage { disabled: disabled, ..page }
}

fn tab_id(id: const u8[:], page_value: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), page_value)
}

fn strip_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "tab-strip")
}

fn viewport_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "tabs-viewport")
}

fn left_edge_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "edge-left")
}

fn right_edge_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "edge-right")
}

fn panel_id(id: const u8[:], idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "panel"), idx)
}

fn new(id: const u8[:], name: const u8[:], initial: i64 = 0) -> Tabs {
    Tabs {
        id_str: id,
        name: name,
        selected: initial,
        previous: -1,
        reveal_selection: true,
        left: kui_ui::slide_snappy(0.0),
        width: kui_ui::slide_snappy(88.0),
        height: kui_ui::slide_new(0.0),
        measured: 0.0,
        motion: kui_ui::phase_clock_new(),
        scroll_x: 0.0,
        bar_width: 0.0,
    }
}

fn first_enabled(pages: const TabPage[:]) -> i64 {
    var i: i64 = 0;
    while i < pages.len {
        if !pages[i].disabled { return i; }
        i += 1;
    }
    -1
}

fn value(tabs: const Tabs&, pages: const TabPage[:]) -> const u8[:], bool {
    if tabs.selected >= 0 && tabs.selected < pages.len {
        return pages[tabs.selected].value, true;
    }
    return "", false;
}

fn choose(tabs: Tabs&, pages: const TabPage[:], idx: i64, rm: bool) -> bool {
    if idx < 0 || idx >= pages.len { return false; }
    if tabs.selected == idx || pages[idx].disabled { return false; }
    tabs.previous = tabs.selected;
    tabs.selected = idx;
    tabs.reveal_selection = true;
    tabs.height.reset(tabs.measured);
    tabs.motion.restart(rm);
    true
}

fn select(tabs: Tabs&, pages: const TabPage[:], key: const u8[:], rm: bool = false) -> bool {
    var i: i64 = 0;
    while i < pages.len {
        if pages[i].value == key {
            return choose(tabs, pages, i, rm || kui::disabled_motion());
        }
        i += 1;
    }
    false
}

fn navigate(tabs: Tabs&, pages: const TabPage[:], key: const u8[:], rm: bool) -> bool {
    let cur = if tabs.selected >= 0 { tabs.selected } else { 0 };
    var next: i64 = -1;
    if key == "Home" {
        var i: i64 = 0;
        while i < pages.len {
            if !pages[i].disabled { next = i; break; }
            i += 1;
        }
    } else if key == "End" {
        var i = pages.len - 1;
        while i >= 0 {
            if !pages[i].disabled { next = i; break; }
            i -= 1;
        }
    } else if key == "Left" {
        var i = cur - 1;
        while i >= 0 {
            if !pages[i].disabled { next = i; break; }
            i -= 1;
        }
        if next < 0 {
            var j = pages.len - 1;
            while j >= 0 {
                if !pages[j].disabled { next = j; break; }
                j -= 1;
            }
        }
    } else {
        var i = cur + 1;
        while i < pages.len {
            if !pages[i].disabled { next = i; break; }
            i += 1;
        }
        if next < 0 {
            var j: i64 = 0;
            while j < pages.len {
                if !pages[j].disabled { next = j; break; }
                j += 1;
            }
        }
    }
    if next >= 0 {
        return choose(tabs, pages, next, rm);
    }
    false
}

fn render_page_body(ui: kui_ui::Ui&, page: TabPage) -> kui_ui::El {
    if page.body_idx >= 0 {
        return kui_ui::El { idx: page.body_idx, ui: ui };
    }
    let p = kui::paint_get();
    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .child(
            kui_ui::text_el(ui, page.body)
                .text_size(14.0)
                .text_center()
                .text_color(p.secondary)
        )
}

fn render(
    tabs: Tabs&,
    ui: kui_ui::Ui&,
    pages: const TabPage[:],
) -> kui_ui::El, TabChanged {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(tabs.id_str);
    let strip_eid = kui_ui::eid_child(base, "tab-strip");
    let vp_eid = kui_ui::eid_child(base, "tabs-viewport");
    let left_edge_eid = kui_ui::eid_child(base, "edge-left");
    let right_edge_eid = kui_ui::eid_child(base, "edge-right");
    let motion_eid = kui_ui::eid_child(base, "motion");
    var changed = false;

    if pages.len == 0 {
        return kui_ui::div(ui).id_u64(base), TabChanged {};
    }
    if tabs.selected < 0 || tabs.selected >= pages.len || pages[tabs.selected].disabled {
        tabs.selected = first_enabled(pages);
        if tabs.selected < 0 {
            return kui_ui::div(ui).id_u64(base), TabChanged {};
        }
    }

    // Restore retained springs, scroll state, and reveal_selection flag.
    var prev_rendered_sel: i64 = -1;
    var had_retained = false;
    {
        let st .= ui.state_of(base);
        if st.initialized {
            had_retained = true;
            tabs.left = st.primary_slide;
            tabs.width = st.secondary_slide;
            tabs.previous = st.int_val;
            tabs.motion = st.clock;
            tabs.measured = st.float_val;
            tabs.reveal_selection = st.bool_val;
            tabs.scroll_x = st.scroll_x;
        }
    }
    {
        let mst .= ui.state_of(motion_eid);
        if mst.initialized {
            tabs.height = mst.primary_slide;
            tabs.bar_width = mst.float_val;
            prev_rendered_sel = mst.int_val;
        }
    }
    // Respect horizontal wheel/trackpad scrolling applied to the viewport container.
    if had_retained {
        let vp_scroll = ui.state_of(vp_eid).scroll_x;
        if abs(vp_scroll - tabs.scroll_x) > 0.01 {
            tabs.scroll_x = vp_scroll;
        }
    }
    // If caller changed tabs.selected programmatically via tabs.select(), reveal it.
    if prev_rendered_sel >= 0 && prev_rendered_sel != tabs.selected {
        tabs.previous = prev_rendered_sel;
        tabs.reveal_selection = true;
        tabs.height.reset(tabs.measured);
        tabs.motion.restart(rm);
    }

    // Observe strip bounds; re-reveal selected tab on container resize.
    let strip_bounds = ui.bounds_of(strip_eid);
    if strip_bounds.size.width > 1.0 {
        if tabs.bar_width > 1.0 && abs(strip_bounds.size.width - tabs.bar_width) > 1.0 {
            tabs.reveal_selection = true;
        }
        tabs.bar_width = strip_bounds.size.width;
    }

    // Process tab click & keyboard navigation (Left/Right/Home/End) moving focus to the new tab.
    var nav_i: i64 = 0;
    while nav_i < pages.len {
        let page = pages[nav_i];
        let tid = kui_ui::eid_child(base, page.value);
        if !page.disabled && ui.was_clicked(tid) {
            if choose(tabs, pages, nav_i, rm) {
                changed = true;
            }
            ui.set_focus(tid, ui.click_from_keyboard);
            break;
        }
        if ui.is_focused(tid) && pages.len > 1 {
            var moved = false;
            if ui.key_pressed_named("Right") {
                moved = navigate(tabs, pages, "Right", rm);
            } else if ui.key_pressed_named("Left") {
                moved = navigate(tabs, pages, "Left", rm);
            } else if ui.key_pressed_named("Home") {
                moved = navigate(tabs, pages, "Home", rm);
            } else if ui.key_pressed_named("End") {
                moved = navigate(tabs, pages, "End", rm);
            }
            if moved {
                changed = true;
                let new_tid = kui_ui::eid_child(base, pages[tabs.selected].value);
                ui.set_focus(new_tid, true);
                break;
            }
        }
        nav_i += 1;
    }

    let idx = tabs.selected;
    let live_panel_eid = panel_id(tabs.id_str, idx);
    let observed_h = ui.bounds_of(live_panel_eid).size.height;
    if observed_h > 1.0 {
        tabs.measured = observed_h;
    }

    // Exact deterministic tab widths matching Rust tabs.rs: (24. + family::measure(label, 14.)).ceil().max(88.)
    var widths: f32[>..] = [];
    widths.resize(pages.len, 88.0);
    var offset: f32 = 0.0;
    var total_w: f32 = 8.0;
    var wi: i64 = 0;
    while wi < pages.len {
        let tw = max(88.0, ceil(24.0 + kui::label_advance(pages[wi].label, 14.0)));
        if wi < idx {
            offset += tw + 4.0;
        }
        widths[wi] = tw;
        total_w += tw;
        if wi > 0 { total_w += 4.0; }
        wi += 1;
    }

    // Sample motion clock & sliding highlight springs.
    let age, clock_active = tabs.motion.time(0.6, rm);
    let f = kui_ui::ease(min(1.0, age / 0.24));
    if tabs.previous < 0 {
        tabs.left.reset(offset);
        tabs.width.reset(widths[idx]);
    } else {
        tabs.left.duration(offset, 0.28, rm);
        tabs.width.duration(widths[idx], 0.28, rm);
    }
    let ind_left, left_active = tabs.left.value(rm);
    let ind_width, width_active = tabs.width.value(rm);
    var anim_active = clock_active || left_active || width_active;

    // Handle horizontal overflow scroll & edge chevron arrows.
    let room = max(0.0, tabs.bar_width - 2.0);
    let max_scroll = max(0.0, total_w - room);
    if room > 0.0 && total_w > room + 1.0 {
        if ui.was_clicked(left_edge_eid) {
            tabs.scroll_x = kui_ui::clampf(tabs.scroll_x - room * 0.75, 0.0, max_scroll);
            tabs.reveal_selection = false;
        } else if ui.was_clicked(right_edge_eid) {
            tabs.scroll_x = kui_ui::clampf(tabs.scroll_x + room * 0.75, 0.0, max_scroll);
            tabs.reveal_selection = false;
        }
        if tabs.reveal_selection {
            let active_left = offset + 4.0;
            let right_edge = active_left + widths[idx];
            if active_left < tabs.scroll_x + 30.0 {
                tabs.scroll_x = max(0.0, active_left - 34.0);
            } else if right_edge > tabs.scroll_x + room - 30.0 {
                tabs.scroll_x = min(max_scroll, right_edge + 34.0 - room);
            }
            tabs.reveal_selection = false;
        }
        tabs.scroll_x = kui_ui::clampf(tabs.scroll_x, 0.0, max_scroll);
    } else {
        tabs.scroll_x = 0.0;
        tabs.reveal_selection = false;
    }
    ui.state_of(vp_eid).scroll_x = tabs.scroll_x;

    // Build sliding indicator + tab items.
    var items = kui_ui::div(ui)
        .relative()
        .flex_row()
        .items_center()
        .p(4.0)
        .gap(4.0)
        .w(total_w)
        .flex_none()
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(4.0)
                .left(4.0 + ind_left)
                .w(ind_width)
                .h(36.0)
                .rounded(radius)
                .border_1()
                .border_color(p.line)
                .bg(p.panel)
                .shadow_sm()
        );

    var ti: i64 = 0;
    while ti < pages.len {
        let page = pages[ti];
        let is_sel = ti == idx;
        let tid = kui_ui::eid_child(base, page.value);
        let hovered = ui.is_hovered(tid);
        let fg = if is_sel || (!page.disabled && hovered) { p.ink } else { p.secondary };

        var tab = kui_ui::div(ui)
            .id_u64(tid)
            .role(kgpui::Role.Tab)
            .aria_label(page.label)
            .selected(is_sel)
            .disabled(page.disabled)
            .relative()
            .flex_none()
            .w(widths[ti])
            .h(36.0)
            .flex_row()
            .items_center()
            .justify_center()
            .rounded(radius)
            .child(
                kui_ui::text_el(ui, page.label)
                    .text_size(14.0)
                    .font_medium()
                    .text_color(fg)
                    .whitespace_nowrap()
            );

        if is_sel {
            tab = tab.tab_index(0).focus_ring(p.ink);
        } else {
            tab = tab.tab_index(-1);
        }
        if page.disabled {
            tab = tab.opacity(0.5).cursor(kgpui::CursorStyle.Arrow);
        } else {
            tab = tab.cursor_pointer();
        }
        items = items.child(tab);
        ti += 1;
    }

    let strip = kui_ui::div(ui)
        .id_u64(vp_eid)
        .flex_row()
        .max_w(total_w)
        .w_full()
        .min_w_0()
        .overflow_x_scroll()
        .child(items);

    var shell = kui_ui::div(ui)
        .id_u64(strip_eid)
        .role(kgpui::Role.TabList)
        .aria_label(tabs.name)
        .relative()
        .w_full()
        .max_w(total_w + 2.0)
        .min_w_0()
        .rounded(radius)
        .overflow_hidden()
        .border_1()
        .border_color(p.line)
        .bg(p.stage)
        .child(strip);

    // Overflow scroll buttons with rotated Down chevron (±PI/2, non-tab-stop).
    if room > 0.0 && total_w > room + 1.0 {
        let half_pi: f32 = (PI as f32) * 0.5;
        if tabs.scroll_x > 1.0 {
            let lbl_l = kui::tr(ui, "Scroll left", "向左滚动");
            shell = shell.child(
                kui_ui::div(ui)
                    .id_u64(left_edge_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(lbl_l)
                    .tab_index(-1)
                    .absolute()
                    .top(0.0)
                    .bottom(0.0)
                    .left(0.0)
                    .w(33.0)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .bg(p.stage)
                    .cursor_pointer()
                    .child(kui::glyph_chevron_rotated(ui, 14.0, p.ink, half_pi))
            );
        }
        if tabs.scroll_x + room + 1.0 < total_w {
            let lbl_r = kui::tr(ui, "Scroll right", "向右滚动");
            shell = shell.child(
                kui_ui::div(ui)
                    .id_u64(right_edge_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(lbl_r)
                    .tab_index(-1)
                    .absolute()
                    .top(0.0)
                    .bottom(0.0)
                    .right(0.0)
                    .w(33.0)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .bg(p.stage)
                    .cursor_pointer()
                    .child(kui::glyph_chevron_rotated(ui, 14.0, p.ink, -half_pi))
            );
        }
    }

    // Directional panel transition (outgoing ghost + incoming slide-fade).
    let direction: f32 = if tabs.previous >= 0 && tabs.previous > idx { -1.0 } else { 1.0 };
    var panel = kui_ui::div(ui)
        .relative()
        .w_full()
        .mt(16.0)
        .flex_col();

    if observed_h > 1.0 && age < 0.6 && tabs.previous >= 0 {
        tabs.height.duration(observed_h, 0.3, rm);
        let h_val, h_active = tabs.height.value(rm);
        if h_active { anim_active = true; }
        if h_val > 1.0 {
            panel = panel.h(h_val).overflow_hidden();
        }
    } else if tabs.previous >= 0 && age < 0.6 && tabs.measured > 1.0 {
        // First visit to a tab before its height is measured: keep previous height smoothly until next frame.
        let h_val, h_active = tabs.height.value(rm);
        if h_active { anim_active = true; }
        if h_val > 1.0 {
            panel = panel.h(h_val).overflow_hidden();
        }
    }

    if age < 0.1 && tabs.previous >= 0 && tabs.previous < pages.len && tabs.previous != idx {
        let prev_page = pages[tabs.previous];
        if prev_page.body_idx < 0 && prev_page.body.len > 0 {
            let leave = kui_ui::ease(age / 0.1);
            panel = panel.child(
                kui_ui::div(ui)
                    .absolute()
                    .top(0.0)
                    .left(-6.0 * direction * leave)
                    .w_full()
                    .opacity(1.0 - leave)
                    .child(render_page_body(ui, prev_page))
            );
        }
    }

    let live = kui_ui::div(ui)
        .id_u64(live_panel_eid)
        .role(kgpui::Role.TabPanel)
        .aria_label(pages[idx].label)
        .relative()
        .left(direction * 8.0 * (1.0 - f))
        .w_full()
        .flex_none()
        .opacity(f)
        .child(render_page_body(ui, pages[idx]));

    panel = panel.child(live);

    // Save retained state including reveal_selection & last rendered selected index.
    {
        let st .= ui.state_of(base);
        st.initialized = true;
        st.primary_slide = tabs.left;
        st.secondary_slide = tabs.width;
        st.scroll_x = tabs.scroll_x;
        st.int_val = tabs.previous;
        st.clock = tabs.motion;
        st.float_val = tabs.measured;
        st.bool_val = tabs.reveal_selection;
    }
    {
        let mst .= ui.state_of(motion_eid);
        mst.initialized = true;
        mst.primary_slide = tabs.height;
        mst.float_val = tabs.bar_width;
        mst.int_val = tabs.selected;
    }
    if anim_active {
        ui.request_animation_frame();
    }

    let root = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .min_w_0()
        .flex_col()
        .items_center()
        .child(shell)
        .child(panel);
    return root, TabChanged {
        value: pages[idx].value,
        index: idx,
        changed: changed,
    };
}

fn render_with_bodies(
    tabs: Tabs&,
    ui: kui_ui::Ui&,
    pages: const TabPage[:],
) -> kui_ui::El, bool {
    let el, ev = render(tabs, ui, pages);
    return el, ev.changed;
}

// Upstream WorkspaceStory ("tabs") exact demo:
// Overview / Activity / Settings with exact bilingual copy in a 420px stage.
fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:tabs");
    var sel: i64 = 0;
    {
        let r .= ui.state_of(sid);
        if r.initialized { sel = r.int_val; }
    }

    let pages: TabPage[3] = [
        tab_page(
            "overview",
            kui::tr(ui, "Overview", "概览"),
            kui::tr(ui, "A calm summary of this workspace and its current health.", "查看工作区概况与当前运行状况。"),
        ),
        tab_page(
            "activity",
            kui::tr(ui, "Activity", "动态"),
            kui::tr(ui, "Emma reviewed the latest changes a few minutes ago.", "艾玛几分钟前审阅了最新更改。"),
        ),
        tab_page(
            "settings",
            kui::tr(ui, "Settings", "设置"),
            kui::tr(ui, "Choose who can publish and receive notifications.", "选择谁可以发布或接收通知。"),
        ),
    ];

    var tabs = new("views", kui::tr(ui, "Workspace views", "工作区视图"), sel);
    let view, _ = render_with_bodies(tabs, ui, pages);

    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.int_val = tabs.selected;
    }

    let stage_w = min(420.0, max(1.0, ui.viewport_w - 32.0));
    kui_ui::div(ui)
        .w(stage_w)
        .flex_col()
        .items_center()
        .min_w_0()
        .child(view)
}
