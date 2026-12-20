// DetailCard (ExpandableCard) — A summary card with smooth spring width expansion,
// rotated chevron, and in-place measured Fold detail disclosure.
// Source-to-source pure-K port of KUI registry/src/components/expandable_card.rs
// and apps/story/src/family_story/navigation.rs.

namespace kui_expandable_card;

import std;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

struct DetailsChanged {
    expanded: bool = false,
    changed: bool = false,
}

struct DetailCard {
    id_str: const u8[:] = "detail-card",
    title: const u8[:] = "Launch checklist",
    summary: const u8[:] = "4 of 6 items complete",
    expanded: bool = false,
    fold: kui_ui::Slide = kui_ui::Slide {},
    measured_h: f32 = 160.0,
}

fn new(
    id: const u8[:] = "detail-card",
    title: const u8[:] = "Launch checklist",
    summary: const u8[:] = "4 of 6 items complete",
) -> DetailCard {
    DetailCard {
        id_str: id,
        title: title,
        summary: summary,
        expanded: false,
        fold: kui_ui::slide_new(0.0),
        measured_h: 160.0,
    }
}

fn set_expanded(dc: DetailCard&, ui: kui_ui::Ui&, v: bool) -> DetailsChanged {
    if dc.expanded == v {
        return DetailsChanged { expanded: dc.expanded, changed: false };
    }
    let rm = kui::disabled_motion() || ui.reduced_motion;
    dc.expanded = v;
    dc.fold.duration(if v { 1.0 } else { 0.0 }, if v { 0.36 } else { 0.24 }, rm);
    DetailsChanged { expanded: dc.expanded, changed: true }
}

fn render(dc: DetailCard&, ui: kui_ui::Ui&, body: kui_ui::El) -> kui_ui::El, DetailsChanged {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(dc.id_str);
    let summary_id = kui_ui::eid_child(base, "summary");
    let inner_id = kui_ui::eid_child(base, "fold-inner");

    // Measure actual natural child height from previous layout pass (160px initial estimate).
    let ib = ui.bounds_of(inner_id);
    if ib.size.height > 1.0 {
        dc.measured_h = ib.size.height;
    }

    var ev = DetailsChanged { expanded: dc.expanded, changed: false };
    if ui.was_clicked(summary_id) {
        ev = set_expanded(dc, ui, !dc.expanded);
    }

    // Keep fold spring target aligned if caller mutated dc.expanded directly.
    let target: f32 = if dc.expanded { 1.0 } else { 0.0 };
    if dc.fold.to != target {
        dc.fold.duration(target, if dc.expanded { 0.36 } else { 0.24 }, rm);
    }

    let a_raw, anim_active = dc.fold.value(rm);
    let a = kui_ui::clamp01(a_raw);
    if anim_active { ui.request_animation_frame(); }

    let w_collapsed = max(1.0, min(390.0, ui.viewport_w - 24.0));
    let w_expanded = max(1.0, min(510.0, ui.viewport_w - 24.0));
    let cur_w = w_collapsed + (w_expanded - w_collapsed) * a;

    let header = kui_ui::div(ui)
        .id_u64(summary_id)
        .role(kgpui::Role.Button)
        .aria_label(dc.title)
        .expanded(dc.expanded)
        .tab_index(0)
        .w_full()
        .px_pad(16.0)
        .py_pad(12.0)
        .rounded(r)
        .hover_bg(p.hover)
        .active_bg(p.line)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(6.0)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .gap(4.0)
                .child(kui_ui::text_el(ui, dc.title).text_size(15.0).line_height(21.3).text_color(p.ink))
                .child(kui_ui::text_el(ui, dc.summary).text_size(12.0).line_height(17.04).text_color(p.secondary))
        )
        .child(kui::glyph_chevron_rotated(ui, 16.0, p.secondary, 3.14159265 * a));

    let content_op = kui_ui::clamp01((a - 0.30) / 0.70);
    let body_wrap = kui_ui::div(ui)
        .w(max(1.0, w_expanded - 2.0))
        .p(16.0)
        .border_t_1()
        .border_color(p.line)
        .opacity(content_op)
        .flex_col()
        .child(body);

    let fold_inner = kui_ui::div(ui)
        .id_u64(inner_id)
        .relative()
        .top(-6.0 * (1.0 - a))
        .opacity(a)
        .flex_none()
        .flex_col()
        .child(body_wrap);

    var fold_outer = kui_ui::div(ui)
        .w_full()
        .flex_none()
        .flex_col()
        .child(fold_inner);
    if a < 0.999 {
        fold_outer = fold_outer
            .h(dc.measured_h * a)
            .overflow_hidden();
    }

    let card = kui_ui::div(ui)
        .id_u64(base)
        .w(cur_w)
        .rounded(r)
        .bg(p.panel)
        .text_color(p.ink)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .flex_col()
        .child(header)
        .child(fold_outer);

    return card, ev;
}

var g_dc: DetailCard = DetailCard {};

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let title_s = kui::tr(ui, "Launch checklist", "发布检查清单");
    let sum_s = kui::tr(ui, "4 of 6 items complete", "已完成 4 / 6 项");
    if ui.begin_demo("demo:expandable-card", true) {
        g_dc = new("launch-checklist", title_s, sum_s);
    }
    g_dc.title = title_s;
    g_dc.summary = sum_s;

    let body = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .gap(8.0)
        .child(kui_ui::text_el(ui, kui::tr(ui, "Two steps remain", "还有两项待完成")).text_size(15.0).text_color(p.ink))
        .child(kui_ui::text_el(ui, kui::tr(ui, "Invite reviewers", "邀请评审人")).text_size(13.0).text_color(p.ink))
        .child(kui_ui::text_el(ui, "Maya Chen · Jonas Weber").text_size(12.0).text_color(p.secondary))
        .child(kui_ui::text_el(ui, kui::tr(ui, "Add release notes", "添加发布说明")).text_size(13.0).text_color(p.ink))
        .child(kui_ui::text_el(ui, kui::tr(ui, "Draft saved on Tuesday", "草稿已于周二保存")).text_size(12.0).text_color(p.secondary));

    let el, _ = g_dc.render(ui, body);
    el
}
