// Chronological entries grouped by day with an inline detail disclosure and animated prepend.
// Direct pure-K port of upstream KUI `registry/src/components/timeline.rs`
// and `apps/story/src/family_story/insights.rs` ("timeline").

namespace kui_timeline;

import std;
import math;
import kgpui;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;

struct TimelineEntry {
    key: i64 = 0,
    group: u8[..48] = [],
    title: u8[..160] = [],
    detail: u8[..160] = [],
    time: u8[..32] = [],
}

fn entry(key: i64, group: const u8[:], title: const u8[:], detail: const u8[:], time: const u8[:]) -> TimelineEntry {
    var g: u8[..48] = [];
    let gn = min(group.len, 48);
    if gn > 0 { g.append(group[0..gn]); }
    var t: u8[..160] = [];
    let tn = min(title.len, 160);
    if tn > 0 { t.append(title[0..tn]); }
    var d: u8[..160] = [];
    let dn = min(detail.len, 160);
    if dn > 0 { d.append(detail[0..dn]); }
    var tm: u8[..32] = [];
    let tmn = min(time.len, 32);
    if tmn > 0 { tm.append(time[0..tmn]); }
    return TimelineEntry { key: key, group: g, title: t, detail: d, time: tm };
}

struct TimelineRow {
    key: i64 = 0,
    entry: TimelineEntry = TimelineEntry {},
    presence_open: bool = true,
    presence: kui_ui::Slide = kui_ui::Slide {},
    presence_h: f32 = 44.0,
    detail_open: bool = false,
    detail: kui_ui::Slide = kui_ui::Slide {},
    detail_h: f32 = 28.0,
    marker: kui_ui::Slide = kui_ui::Slide {},
    stem: kui_ui::Slide = kui_ui::Slide {},
}

fn row_new(key: i64, ent: TimelineEntry, visible: bool) -> TimelineRow {
    let v: f32 = if visible { 1.0 } else { 0.0 };
    TimelineRow {
        key: key,
        entry: ent,
        presence_open: visible,
        presence: kui_ui::slide_new(v),
        presence_h: 44.0,
        detail_open: false,
        detail: kui_ui::slide_new(0.0),
        detail_h: 28.0,
        marker: kui_ui::slide_new(v),
        stem: kui_ui::slide_new(v),
    }
}

struct Timeline {
    id: u8[..64],
    next_key: i64,
    rows: TimelineRow[>..],
}

fn new(id: const u8[:], entries: const TimelineEntry[:]) -> Timeline {
    var tid: u8[..64] = [];
    let n0 = min(id.len, 64);
    if n0 > 0 { tid.append(id[0..n0]); }
    var rows: TimelineRow[>..] = [];
    rows.resize(entries.len, TimelineRow {});
    var max_k: i64 = 0;
    var i: i64 = 0;
    while i < entries.len {
        let k = entries[i].key;
        rows[i] = row_new(k, entries[i], true);
        if k >= max_k { max_k = k + 1; }
        i += 1;
    }
    return Timeline { id: tid, next_key: max(entries.len, max_k), rows: rows };
}

fn prepend(tl: Timeline&, ent_in: TimelineEntry, rm: bool = false) {
    var ent = ent_in;
    let key = tl.next_key;
    tl.next_key += 1;
    ent.key = key;
    var r = row_new(key, ent, false);
    r.presence_open = true;
    r.presence.duration(1.0, 0.4, rm);
    r.marker.duration(1.0, 0.26, rm);
    r.stem.delayed(1.0, 0.4, 0.10, rm);

    let old_n = tl.rows.len;
    tl.rows.resize(old_n + 1, TimelineRow {});
    var idx = old_n;
    while idx > 0 {
        tl.rows[idx] = tl.rows[idx - 1];
        idx -= 1;
    }
    tl.rows[0] = r;
}

fn fold_box(
    ui: kui_ui::Ui&,
    meas_eid: u64,
    frac: f32,
    saved_h: f32&,
    body: kui_ui::El,
) -> kui_ui::El {
    let a = kui_ui::clamp01(frac);
    let prev_b = ui.bounds_of(meas_eid);
    if prev_b.size.height > 0.5 {
        saved_h = prev_b.size.height;
    }
    var outer = kui_ui::div(ui).w_full().flex_col().flex_none();
    if a < 0.999 {
        outer = outer.h(saved_h * a).overflow_hidden();
    }
    outer.child(
        kui_ui::div(ui)
            .id_u64(meas_eid)
            .w_full()
            .relative()
            .top(-6.0 * (1.0 - a))
            .opacity(a)
            .flex_col()
            .flex_none()
            .child(body)
    )
}

fn render(tl: Timeline&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;

    let root_eid = kui_ui::eid_hash(tl.id);
    let item_base = kui_ui::eid_child(root_eid, "item");

    var clicked_key: i64 = -1;
    var ci: i64 = 0;
    while ci < tl.rows.len {
        let k = tl.rows[ci].key;
        if ui.was_clicked(kui_ui::eid_index(item_base, k)) {
            clicked_key = k;
            break;
        }
        ci += 1;
    }
    if clicked_key >= 0 {
        var di: i64 = 0;
        while di < tl.rows.len {
            let open = tl.rows[di].key == clicked_key && !tl.rows[di].detail_open;
            if tl.rows[di].detail_open != open {
                tl.rows[di].detail_open = open;
                tl.rows[di].detail.duration(if open { 1.0 } else { 0.0 }, if open { 0.4 } else { 0.28 }, reduced);
            }
            di += 1;
        }
        ui.request_animation_frame();
    }

    var list = kui_ui::div(ui)
        .id(tl.id)
        .role(kgpui::Role.Feed)
        .w_full()
        .max_w(480.0)
        .max_h(320.0)
        .overflow_y_scroll()
        .flex_col();

    var last_group: u8[..48] = [];
    var has_group = false;
    var i: i64 = 0;
    while i < tl.rows.len {
        let k = tl.rows[i].key;
        if !has_group || last_group != tl.rows[i].entry.group {
            last_group = tl.rows[i].entry.group;
            has_group = true;
            list = list.child(
                kui_ui::div(ui)
                    .py_pad(8.0)
                    .child(
                        kui_ui::text_el(ui, tl.rows[i].entry.group)
                            .text_size(15.0)
                            .line_height(20.0)
                            .font_semibold()
                            .text_color(p.ink)
                    )
            );
        }

        let is_open = tl.rows[i].detail_open;
        let pv, p_act = tl.rows[i].presence.value(reduced);
        let dv, d_act = tl.rows[i].detail.value(reduced);
        let mv, m_act = tl.rows[i].marker.value(reduced);
        let sv, s_act = tl.rows[i].stem.value(reduced);
        if p_act || d_act || m_act || s_act { ui.request_animation_frame(); }

        let pres_f = kui_ui::clamp01(pv);
        let det_f = kui_ui::clamp01(dv);
        let mark_f = kui_ui::clamp01(mv);
        let stem_f = kui_ui::clamp01(sv);

        let ieid = kui_ui::eid_index(item_base, k);
        var item_btn = kui_ui::div(ui)
            .id_u64(ieid)
            .role(kgpui::Role.Button)
            .aria_label(tl.rows[i].entry.title)
            .expanded(is_open)
            .tab_index(0)
            .w_full()
            .h(34.0)
            .px_pad(12.0)
            .rounded(r_surf)
            .bg(p.panel)
            .hover_bg(p.hover)
            .cursor_pointer()
            .focus_ring(p.focus)
            .overflow_hidden()
            .flex_row()
            .items_center()
            .justify_start()
            .child(
                kui_ui::text_el(ui, tl.rows[i].entry.title)
                    .text_size(13.0)
                    .line_height(19.6)
                    .font_medium()
                    .text_color(p.ink)
            );
        if ui.control_pressed(ieid) { item_btn = item_btn.opacity(0.74); }

        var copy = kui_ui::div(ui)
            .flex_1()
            .min_w(0.0)
            .flex_col()
            .child(item_btn);

        if is_open || det_f > 0.001 {
            let det_meas = kui_ui::eid_index(kui_ui::eid_child(root_eid, "det-meas"), k);
            let det_body = kui_ui::div(ui)
                .pl(12.0)
                .pb(4.0)
                .child(
                    kui_ui::text_el(ui, tl.rows[i].entry.detail)
                        .text_size(12.0)
                        .line_height(17.0)
                        .text_color(p.secondary)
                );
            copy = copy.child(fold_box(ui, det_meas, det_f, tl.rows[i].detail_h, det_body));
        }

        let dot_sz = 7.0 * (0.4 + 0.6 * mark_f);
        var rail = kui_ui::div(ui)
            .relative()
            .w(12.0)
            .flex_none()
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .top(20.0)
                    .bottom(0.0)
                    .left(5.0)
                    .w(1.0)
                    .child(
                        kui_ui::div(ui)
                            .w_full()
                            .h_pct(stem_f)
                            .bg(p.line)
                    )
            )
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .top(12.0)
                    .left(2.0 + (7.0 - dot_sz) * 0.5)
                    .size(dot_sz)
                    .rounded_full()
                    .bg(p.secondary.opacity(mark_f))
            );
        // Exact Rust .self_stretch() so the 1px vertical stem stretches across expanded details.
        rail.ui.nodes[rail.idx].style.align_self = kui_ui::Align.Stretch;
        rail.ui.nodes[rail.idx].style.has_align_self = true;

        let body = kui_ui::div(ui)
            .w_full()
            .py_pad(2.0)
            .flex_row()
            .items_start()
            .gap(8.0)
            .child(rail)
            .child(copy)
            .child(
                kui_ui::text_el(ui, tl.rows[i].entry.time)
                    .flex_none()
                    .pt(8.0)
                    .text_size(12.0)
                    .line_height(17.0)
                    .text_color(p.secondary)
                    .whitespace_nowrap()
            );

        let pres_meas = kui_ui::eid_index(kui_ui::eid_child(root_eid, "pres-meas"), k);
        list = list.child(fold_box(ui, pres_meas, pres_f, tl.rows[i].presence_h, body));
        i += 1;
    }

    return list;
}

var g_demo_tl: Timeline = Timeline { id: [], next_key: 0, rows: [] };
var g_demo_tl_owner: i64 = -1;

fn init_demo_timeline(ui: const kui_ui::Ui&) -> Timeline {
    var entries: TimelineEntry[>..] = [];
    entries.push(entry(
        0,
        kui::tr(ui, "Today", "今天"),
        kui::tr(ui, "Emma merged the checkout redesign", "Emma 合并了结算页改版"),
        "PR #482",
        "11m",
    ));
    entries.push(entry(
        1,
        kui::tr(ui, "Today", "今天"),
        kui::tr(ui, "Staging deploy passed", "预发布部署通过"),
        "Build 1,284",
        "1h",
    ));
    entries.push(entry(
        2,
        kui::tr(ui, "Today", "今天"),
        kui::tr(ui, "Ava commented on billing", "Ava 评论了账单设置"),
        kui::tr(ui, "Design review", "设计审阅"),
        "2h",
    ));
    entries.push(entry(
        3,
        kui::tr(ui, "Friday", "周五"),
        kui::tr(ui, "Release notes updated", "更新发布说明"),
        "v2.8",
        "17:40",
    ));
    new("timeline-scroll", entries)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;

    let state_eid = kui_ui::eid_hash("timeline-demo-state");
    let add_eid = kui_ui::eid_hash("timeline-add-update");

    var need_init = false;
    var added_count: i64 = 0;
    {
        let st .= ui.state_of(state_eid);
        if !st.initialized || g_demo_tl_owner != ui.kg_session_id || st.bool_val != zh {
            st.initialized = true;
            st.int_val = 0;
            st.bool_val = zh;
            need_init = true;
        }
        added_count = st.int_val;
    }
    if need_init {
        g_demo_tl = init_demo_timeline(ui);
        g_demo_tl_owner = ui.kg_session_id;
    }

    if ui.was_clicked(add_eid) {
        added_count += 1;
        {
            let st .= ui.state_of(state_eid);
            st.int_val = added_count;
        }
        var title_s: u8[>..] = [];
        format(title_s, kui::tr(ui, "Project update", "项目动态"), " ", added_count);
        g_demo_tl.prepend(entry(
            0,
            kui::tr(ui, "Today", "今天"),
            title_s,
            kui::tr(ui, "Published to the team timeline", "已发布到团队时间线"),
            kui::tr(ui, "Now", "刚刚"),
        ), rm);
        ui.request_animation_frame();
    }

    let list_el = g_demo_tl.render(ui);

    let add_lbl = kui::tr(ui, "Add update", "添加动态");
    let prim_bg, prim_fg = kui::tone_colors(p, kui::Tone.Primary);
    var add_btn = kui_ui::div(ui)
        .id_u64(add_eid)
        .role(kgpui::Role.Button)
        .aria_label(add_lbl)
        .tab_index(0)
        .flex_none()
        .h(34.0)
        .px_pad(12.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(prim_bg)
        .hover_bg(kui::primary_hover(p, 0.12))
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, add_lbl)
                .text_size(13.0)
                .line_height(19.6)
                .font_medium()
                .text_color(prim_fg)
                .whitespace_nowrap()
        );
    if ui.control_pressed(add_eid) { add_btn = add_btn.opacity(0.74); }

    let header = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(4.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Checkout redesign", "结算页改版"))
                .text_size(15.0)
                .line_height(20.0)
                .font_semibold()
                .text_color(p.ink)
        )
        .child(add_btn);

    return kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(520.0)
                .p(16.0)
                .rounded(r_surf)
                .border_1()
                .border_color(p.line)
                .bg(p.panel)
                .flex_col()
                .gap(16.0)
                .child(header)
                .child(list_el)
        );
}
