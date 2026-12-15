// Host-controlled daily goals, animated as concentric tick rings.
// Direct pure-K port of upstream KUI `registry/src/components/activity_rings.rs`
// and `apps/story/src/extra_story/charts.rs` ("activity-rings").

namespace kui_activity_rings;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.draw;
import engine.path;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;
import primitives.glyph;
import components.animated_counter;

struct ActivityGoal {
    id: u8[..32],
    label: u8[..64],
    unit: u8[..32],
    goal: f32,
    color: kgpui::Hsla,
}

fn goal(id: const u8[:], label: const u8[:], goal_val: f32, unit: const u8[:], color: kgpui::Hsla) -> ActivityGoal {
    var gid: u8[..32] = [];
    let il = min(id.len, 32);
    if il > 0 { gid.append(id[0..il]); }
    var gl: u8[..64] = [];
    let ll = min(label.len, 64);
    if ll > 0 { gl.append(label[0..ll]); }
    var gu: u8[..32] = [];
    let ul = min(unit.len, 32);
    if ul > 0 { gu.append(unit[0..ul]); }
    ActivityGoal { id: gid, label: gl, unit: gu, goal: goal_val, color: color }
}

struct ActivityValue {
    goal_id: u8[..32] = [],
    value: f32 = 0.0,
}

fn val_entry(goal_id: const u8[:], v: f32) -> ActivityValue {
    var gid: u8[..32] = [];
    let il = min(goal_id.len, 32);
    if il > 0 { gid.append(goal_id[0..il]); }
    ActivityValue { goal_id: gid, value: v }
}

struct ActivityDay {
    id: u8[..32],
    label: u8[..32],
    entries: ActivityValue[..8],
}

fn day_new(id: const u8[:], label: const u8[:], entries: const ActivityValue[:]) -> ActivityDay {
    var did: u8[..32] = [];
    let il = min(id.len, 32);
    if il > 0 { did.append(id[0..il]); }
    var dlbl: u8[..32] = [];
    let ll = min(label.len, 32);
    if ll > 0 { dlbl.append(label[0..ll]); }
    var out: ActivityValue[..8] = [];
    var i: i64 = 0;
    while i < entries.len && out.len < 8 {
        out.push(entries[i]);
        i += 1;
    }
    ActivityDay { id: did, label: dlbl, entries: out }
}

// Legacy 3-goal helper mapping cleanly to ID-keyed entries for the demo goals
fn day(id: const u8[:], label: const u8[:], v0: f32, v1: f32, v2: f32) -> ActivityDay {
    let entries: ActivityValue[3] = [
        val_entry("deep", v0),
        val_entry("writing", v1),
        val_entry("reading", v2),
    ];
    day_new(id, label, entries)
}

fn day_value(d: const ActivityDay&, goal_id: const u8[:]) -> f32 {
    var i: i64 = 0;
    while i < d.entries.len {
        if d.entries[i].goal_id == goal_id {
            let v = d.entries[i].value;
            if is_finite(v) && v > 0.0 { return v; }
            return 0.0;
        }
        i += 1;
    }
    0.0
}

struct ActivityDayChanged {
    day: u8[..32] = [],
    index: i64 = 0,
    emitted: bool = false,
}

struct ActivityGoalClosed {
    goal: u8[..32] = [],
    day: u8[..32] = [],
}

struct ActivityRings {
    id: u8[..64],
    title: u8[..96],
    goals: ActivityGoal[..4],
    days: ActivityDay[..14],
    day: i64 = 0,
    surface: bool = true,
    last_day_changed: ActivityDayChanged = ActivityDayChanged {},
    closed_goals: ActivityGoalClosed[..8] = [],
}

fn new(id: const u8[:], title: const u8[:], goals: ActivityGoal[..4], days: ActivityDay[..14], surface: bool = true) -> ActivityRings {
    var aid: u8[..64] = [];
    let il = min(id.len, 64);
    if il > 0 { aid.append(id[0..il]); }
    var at: u8[..96] = [];
    let tl = min(title.len, 96);
    if tl > 0 { at.append(title[0..tl]); }
    let init_day = if days.len > 0 { days.len - 1 } else { 0 };
    ActivityRings {
        id: aid,
        title: at,
        goals: goals,
        days: days,
        day: init_day,
        surface: surface,
        last_day_changed: ActivityDayChanged {},
        closed_goals: [],
    }
}

fn with_day(ar: ActivityRings, index: i64) -> ActivityRings {
    let clamped = if ar.days.len > 0 { max(0, min(ar.days.len - 1, index)) } else { 0 };
    ActivityRings { day: clamped, ..ar }
}

fn with_surface(ar: ActivityRings, surface: bool) -> ActivityRings {
    ActivityRings { surface: surface, ..ar }
}

fn selected_day(ar: const ActivityRings&) -> i64 {
    ar.day
}

fn set_day(ar: ActivityRings&, index: i64) {
    if index < 0 || index >= ar.days.len || index == ar.day { return; }
    ar.day = index;
    ar.last_day_changed = ActivityDayChanged {
        day: ar.days[index].id,
        index: index,
        emitted: true,
    };
}

// Replace days preserving selected day by ID; emits ActivityGoalClosed ONLY when
// the matching selected day ID crosses from < goal to >= goal (matches Rust test!).
fn set_days(ar: ActivityRings&, days: const ActivityDay[:]) {
    var has_old = ar.day >= 0 && ar.day < ar.days.len;
    var matched_idx: i64 = -1;
    if has_old {
        let old_id = ar.days[ar.day].id;
        var i: i64 = 0;
        while i < days.len {
            if days[i].id == old_id {
                matched_idx = i;
                break;
            }
            i += 1;
        }
    }
    if has_old && matched_idx >= 0 {
        let old_d = ar.days[ar.day];
        let next_d = days[matched_idx];
        var gi: i64 = 0;
        while gi < ar.goals.len {
            let g = ar.goals[gi];
            if is_finite(g.goal) && g.goal > 0.0 && day_value(old_d, g.id) < g.goal && day_value(next_d, g.id) >= g.goal {
                if ar.closed_goals.len < 8 {
                    ar.closed_goals.push(ActivityGoalClosed { goal: g.id, day: next_d.id });
                }
            }
            gi += 1;
        }
    }
    ar.days.resize(0);
    var i: i64 = 0;
    while i < days.len && ar.days.len < 14 {
        ar.days.push(days[i]);
        i += 1;
    }
    if matched_idx >= 0 {
        ar.day = matched_idx;
    } else if ar.days.len > 0 {
        ar.day = ar.days.len - 1;
    } else {
        ar.day = 0;
    }
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn key_activates(ui: const kui_ui::Ui&, eid: u64) -> bool {
    let key_act = ui.is_focused(eid)
        && (ui.key_pressed_named("Return")
            || ui.key_pressed_named("Enter")
            || ui.key_pressed_named("Space")
            || ui.key_pressed_named(" "));
    ui.was_clicked(eid) || (key_act && !ui.was_clicked_keyboard(eid))
}

fn paint_main_dial(
    ui: kui_ui::Ui&,
    dial_size: f32,
    colors: const kgpui::Hsla[:],
    progs: const f32[:],
    highlighted: i64,
    p: kui::Paint,
    dial_bg: kgpui::Hsla,
    dark: bool,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let cx = dial_size * 0.5;
    let cy = dial_size * 0.5;
    let scale = dial_size / 220.0;
    let track_alpha: f32 = if dark { 0.14 } else { 0.12 };
    let tau: f32 = 6.2831853;
    let half_pi: f32 = 1.5707963;

    var idx: i64 = 0;
    while idx < colors.len {
        let outer_u: f32 = 106.0 - 20.0 * (idx);
        if outer_u <= 20.0 { break; }
        let mid_u = outer_u - 6.5;
        let ticks_raw: i64 = (round((tau * mid_u / 11.0) / 4.0) as i64) * 4;
        let ticks: i64 = max(4, ticks_raw);
        let outer = (outer_u - 1.0) * scale;
        let inner = (outer_u - 12.0) * scale;
        let alpha: f32 = if highlighted < 0 || highlighted == idx { 1.0 } else { 0.22 };
        let prog = progs[idx];

        var tick: i64 = 0;
        while tick < ticks {
            let turn: f32 = (tick as f32) / (ticks);
            let ang = tau * turn;
            let ca = cos(ang);
            let sa = sin(ang);
            let p0 = kgpui::Point { x: cx + ca * inner, y: cy + sa * inner };
            let p1 = kgpui::Point { x: cx + ca * outer, y: cy + sa * outer };

            pb.reset();
            pb.move_to(p0);
            pb.line_to(p1);
            pb.stroke_into(dl, 2.2 * scale, p.ink.opacity(track_alpha * alpha), false);

            if prog * (ticks) > (tick) {
                pb.reset();
                pb.move_to(p0);
                pb.line_to(p1);
                pb.stroke_into(dl, 2.6 * scale, colors[idx].opacity(alpha), false);
            }
            tick += 1;
        }

        let extra = kui_ui::clamp01(prog - 1.0);
        if extra > 0.0 {
            let lap = (outer_u - 17.0) * scale;
            let steps: i64 = max(1, ceil((ticks) * extra) as i64);
            pb.reset();
            var st: i64 = 0;
            while st <= steps {
                let turn: f32 = extra * ((st as f32) / (steps));
                let ang = tau * turn;
                let pt = kgpui::Point { x: cx + cos(ang) * lap, y: cy + sin(ang) * lap };
                if st == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
                st += 1;
            }
            pb.stroke_into(dl, 1.5 * scale, colors[idx].opacity(alpha), false);
        }

        // Radial pointer on midline at current progress
        let p_ang = -half_pi + tau * prog;
        let mid = mid_u * scale;
        let half_len = 5.5 * scale;
        let head = kgpui::Point { x: cx + cos(p_ang) * (mid - half_len), y: cy + sin(p_ang) * (mid - half_len) };
        let tail = kgpui::Point { x: cx + cos(p_ang) * (mid + half_len), y: cy + sin(p_ang) * (mid + half_len) };

        pb.reset();
        pb.move_to(head);
        pb.line_to(tail);
        pb.stroke_into(dl, 10.0 * scale, dial_bg, false);

        pb.reset();
        pb.move_to(head);
        pb.line_to(tail);
        pb.stroke_into(dl, 6.0 * scale, p.ink, false);
        idx += 1;
    }

    kui_ui::canvas_el(ui, dial_size, dial_size, dl.vertices)
}

fn paint_mini_rings(
    ui: kui_ui::Ui&,
    sz: f32,
    colors: const kgpui::Hsla[:],
    shares: const f32[:],
    ink: kgpui::Hsla,
    dark: bool,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let cx = sz * 0.5;
    let cy = sz * 0.5;
    let scale = sz / 32.0;
    let track_alpha: f32 = if dark { 0.14 } else { 0.12 };
    let tau: f32 = 6.2831853;

    var r: i64 = 0;
    while r < colors.len {
        let radius: f32 = (14.0 - 4.5 * (r)) * scale;
        pb.reset();
        pb.add_circle(cx, cy, radius, 48);
        pb.stroke_into(dl, 3.0 * scale, ink.opacity(track_alpha), true);

        let sh = kui_ui::clamp01(shares[r]);
        if sh > 0.001 {
            let steps = max(1, round(48.0 * sh) as i64);
            pb.reset();
            var st: i64 = 0;
            while st <= steps {
                let ang = tau * sh * ((st as f32) / (steps));
                let pt = kgpui::Point { x: cx + cos(ang) * radius, y: cy + sin(ang) * radius };
                if st == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
                st += 1;
            }
            pb.stroke_into(dl, 3.0 * scale, colors[r], false);
        }
        r += 1;
    }
    kui_ui::canvas_el(ui, sz, sz, dl.vertices)
}

fn render(ar: const ActivityRings&, ui: kui_ui::Ui&, selected_day: i64&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let reduced = is_reduced(ui);
    let dark = p.panel.l < 0.5;

    let root_eid = kui_ui::eid_hash(ar.id);
    let ng = ar.goals.len;
    let nd = ar.days.len;

    var cur_day = selected_day;
    if nd > 0 {
        if cur_day < 0 || cur_day >= nd { cur_day = nd - 1; }
    } else {
        cur_day = 0;
    }

    // Active (clicked) goal stored in root_eid.int_val (-1 = none)
    var active_goal: i64 = -1;
    {
        let st .= ui.state_of(root_eid);
        if !st.initialized {
            st.initialized = true;
            st.int_val = -1;
        }
        active_goal = st.int_val;
    }

    // Process day button clicks & keyboard RadioGroup navigation on #activity-week
    let week_eid = kui_ui::eid_child(root_eid, "activity-week");
    let day_base = kui_ui::eid_child(root_eid, "activity-day");
    var any_day_focused = ui.is_focused(week_eid);
    var di: i64 = 0;
    while di < nd {
        let deid = kui_ui::eid_index(day_base, di);
        if ui.is_focused(deid) { any_day_focused = true; }
        if ui.was_clicked(deid) {
            cur_day = di;
            ui.set_focus(deid, ui.click_from_keyboard);
        }
        di += 1;
    }
    if any_day_focused && nd > 0 {
        var next_d: i64 = -1;
        if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") {
            next_d = (cur_day + nd - 1) % nd;
        } else if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") {
            next_d = (cur_day + 1) % nd;
        } else if ui.key_pressed_named("Home") {
            next_d = 0;
        } else if ui.key_pressed_named("End") {
            next_d = nd - 1;
        }
        if next_d >= 0 {
            cur_day = next_d;
            ui.set_focus(kui_ui::eid_index(day_base, next_d), true);
        }
    }
    selected_day = cur_day;

    // Goal legend hovers & clicks / keyboard activation
    let goal_base = kui_ui::eid_child(root_eid, "activity-goal");
    var hovered_goal: i64 = -1;
    var gi: i64 = 0;
    while gi < ng {
        let geid = kui_ui::eid_index(goal_base, gi);
        if ui.is_hovered(geid) { hovered_goal = gi; }
        if key_activates(ui, geid) {
            active_goal = if active_goal == gi { -1 } else { gi };
        }
        gi += 1;
    }

    // Hit-test concentric rings on the main dial (click unnested from hover for touch/synthetic clicks)
    let visual_eid = kui_ui::eid_child(root_eid, "activity-rings-visual");
    let vis_bounds = ui.bounds_of(visual_eid);
    if vis_bounds.size.width > 1.0 && vis_bounds.size.height > 1.0 && (ui.is_hovered(visual_eid) || ui.was_clicked(visual_eid)) {
        let mx = ui.mouse_pos.x - vis_bounds.origin.x - vis_bounds.size.width * 0.5;
        let my = ui.mouse_pos.y - vis_bounds.origin.y - vis_bounds.size.height * 0.5;
        let dist = sqrt(mx * mx + my * my);
        let min_dim = min(vis_bounds.size.width, vis_bounds.size.height);
        gi = 0;
        while gi < ng {
            let outer: f32 = 106.0 - 20.0 * (gi);
            let mid = (outer - 6.5) * min_dim / 220.0;
            if mid >= 8.0 && abs(dist - mid) <= 8.0 {
                if ui.is_hovered(visual_eid) { hovered_goal = gi; }
                if ui.was_clicked(visual_eid) {
                    active_goal = if active_goal == gi { -1 } else { gi };
                }
                break;
            }
            gi += 1;
        }
    }

    {
        let st .= ui.state_of(root_eid);
        st.int_val = active_goal;
    }

    let highlighted: i64 = if hovered_goal >= 0 { hovered_goal } else { active_goal };

    // Animate per-ring progress slides (starts from 0.0 -> target on mount unless reduced motion!)
    let ring_base = kui_ui::eid_child(root_eid, "ring-slide");
    var colors: kgpui::Hsla[..4] = [];
    var progs: f32[..4] = [];
    var sum_clamped: f32 = 0.0;
    var desc_buf: u8[>..] = [];
    gi = 0;
    while gi < ng {
        let g = ar.goals[gi];
        let gval = g.goal;
        let cur_v: f32 = if nd > 0 { day_value(ar.days[cur_day], g.id) } else { 0.0 };
        let target: f32 = if is_finite(gval) && gval > 0.0 { kui_ui::clampf(cur_v / gval, 0.0, 2.0) } else { 0.0 };
        sum_clamped = sum_clamped + kui_ui::clamp01(target);

        let pct_i = if is_finite(gval) && gval > 0.0 { round((cur_v / gval) * 100.0) as i64 } else { 0 };
        if gi > 0 { desc_buf.append(", "); }
        format(desc_buf, g.label, " ", round(cur_v) as i64, " ", g.unit, " / ", round(gval) as i64, " (", pct_i, "%)");

        let reid = kui_ui::eid_index(ring_base, gi);
        var shown_p = target;
        {
            let st .= ui.state_of(reid);
            if !st.initialized {
                st.initialized = true;
                st.primary_slide = kui_ui::slide_new(if reduced { target } else { 0.0 });
                st.primary_slide.duration(target, 0.4, reduced);
            } else if abs(st.primary_slide.to - target) > 0.001 {
                st.primary_slide.duration(target, 0.4, reduced);
            }
            let pv, act = st.primary_slide.value(reduced);
            shown_p = kui_ui::clampf(pv, 0.0, 2.0);
            if act { ui.request_animation_frame(); }
        }
        colors.push(g.color);
        progs.push(shown_p);
        gi += 1;
    }

    let mean_pct_f64: f64 = if ng > 0 { ((sum_clamped / (ng)) * 100.0) } else { 0.0 };

    // Responsive compact breakpoint measured from component width (< 480.0, fallback viewport_w)
    let root_b = ui.bounds_of(root_eid);
    let measured_w = if root_b.size.width > 1.0 { root_b.size.width } else { min(608.0, ui.viewport_w) };
    let compact = measured_w < 480.0;
    let dial_size: f32 = if compact { 184.0 } else { 216.0 };
    let center_size: f32 = if compact { 30.0 } else { 36.0 };
    let legend_h: f32 = if compact { 52.0 } else { 56.0 };
    let legend_pad: f32 = if compact { 8.0 } else { 10.0 };
    let swatch_h: f32 = if compact { 30.0 } else { 32.0 };
    let dial_bg = if ar.surface { p.panel } else { p.stage };
    let active_bg = if dark { p.tray } else if ar.surface { p.stage } else { p.panel };

    let dial_canvas = paint_main_dial(ui, dial_size, colors, progs, highlighted, p, dial_bg, dark);

    // Center readout (AnimatedCounter when resting, value + unit when goal highlighted)
    var center_line = kui_ui::div(ui)
        .flex_row()
        .items_end()
        .justify_center();
    var center_sub: u8[>..] = [];
    if highlighted >= 0 && highlighted < ng {
        let v: f32 = if nd > 0 { day_value(ar.days[cur_day], ar.goals[highlighted].id) } else { 0.0 };
        var num_s: u8[>..] = [];
        format(num_s, round(v) as i64);
        center_line = center_line
            .child(kui_ui::text_el(ui, num_s).text_size(center_size).line_height(center_size).text_color(p.ink))
            .child(kui_ui::text_el(ui, ar.goals[highlighted].unit).ml(1.0).text_size(16.0).text_color(p.secondary));
        center_sub.append(ar.goals[highlighted].label);
    } else {
        let ctr = kui_animated_counter::new("activity-center", mean_pct_f64)
            .with_size(center_size)
            .with_wheel_style(1.0, 0.16, kui_ui::FontWeight.Regular)
            .with_animate_on_view(true)
            .with_accessibility(false);
        center_line = center_line
            .child(kui_animated_counter::render_u64(ctr, ui, kui_ui::eid_child(root_eid, "center-counter")))
            .child(kui_ui::text_el(ui, "%").ml(1.0).text_size(16.0).text_color(p.secondary));
        center_sub.append(kui::tr(ui, "of goals", "目标"));
    }

    let visual = kui_ui::div(ui)
        .id_u64(visual_eid)
        .role(kgpui::Role.Image)
        .aria_label(desc_buf)
        .relative()
        .flex_none()
        .size(dial_size)
        .cursor_pointer()
        .child(dial_canvas)
        .child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .flex_col()
                .items_center()
                .justify_center()
                .gap(2.0)
                .child(center_line)
                .child(
                    kui_ui::text_el(ui, center_sub)
                        .max_w(112.0)
                        .truncate()
                        .text_size(12.0)
                        .line_height(15.0)
                        .text_color(p.secondary),
                ),
        );

    // Legend buttons (Role.Button, tab_index 0, aria_toggled, aria_label, 52/56px height)
    var legend = kui_ui::div(ui)
        .flex_1()
        .min_w(0.0)
        .flex_col()
        .gap(2.0);
    if compact { legend = legend.w_full(); }

    gi = 0;
    while gi < ng {
        let g = ar.goals[gi];
        let geid = kui_ui::eid_index(goal_base, gi);
        let cur_v: f32 = if nd > 0 { day_value(ar.days[cur_day], g.id) } else { 0.0 };
        let gval = g.goal;
        let pct: i64 = if is_finite(gval) && gval > 0.0 { round((cur_v / gval) * 100.0) as i64 } else { 0 };
        var sub_txt: u8[>..] = [];
        format(sub_txt, round(cur_v) as i64, " / ", round(gval) as i64, " ", g.unit);
        var pct_txt: u8[>..] = [];
        format(pct_txt, pct, "%");
        var goal_aria: u8[>..] = [];
        format(goal_aria, g.label, " ", round(cur_v) as i64, " / ", round(gval) as i64, " ", g.unit, " (", pct, "%)");

        let is_hi = highlighted == gi;
        let is_dim = highlighted >= 0 && highlighted != gi;
        let is_act = active_goal == gi;
        let row_bg = if is_hi || ui.is_hovered(geid) { active_bg } else { kui_ui::transparent_black() };

        legend = legend.child(
            kui_ui::div(ui)
                .id_u64(geid)
                .role(kgpui::Role.Button)
                .aria_label(goal_aria)
                .aria_toggled(if is_act { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(0)
                .w_full()
                .min_h(legend_h)
                .px_pad(12.0)
                .py_pad(legend_pad)
                .rounded(r_surf)
                .bg(row_bg)
                .opacity(if is_dim { 0.5 } else { 1.0 })
                .cursor_pointer()
                .flex_row()
                .items_center()
                .gap(12.0)
                .child(kui_ui::div(ui).flex_none().w(3.0).h(swatch_h).rounded(2.0).bg(g.color))
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w(0.0)
                        .flex_col()
                        .gap(2.0)
                        .child(
                            kui_ui::text_el(ui, g.label)
                                .text_size(14.0)
                                .line_height(20.0)
                                .font_medium()
                                .text_color(p.ink),
                        )
                        .child(
                            kui_ui::text_el(ui, sub_txt)
                                .text_size(12.0)
                                .text_color(p.secondary),
                        ),
                )
                .child(
                    kui_ui::text_el(ui, pct_txt)
                        .flex_none()
                        .text_size(14.0)
                        .text_color(p.secondary)
                        .whitespace_nowrap(),
                ),
        );
        gi += 1;
    }

    // Week strip (Role.RadioGroup + Role.RadioButton with roving tab_index, h=65, lh=16.8)
    var week = kui_ui::div(ui)
        .id_u64(week_eid)
        .role(kgpui::Role.RadioGroup)
        .aria_label(kui::tr(ui, "Choose a day", "选择日期"))
        .w_full()
        .flex_row()
        .flex_wrap()
        .gap(2.0);
    di = 0;
    while di < nd {
        let deid = kui_ui::eid_index(day_base, di);
        var shares: f32[..4] = [];
        gi = 0;
        while gi < ng {
            let gval = ar.goals[gi].goal;
            let v = day_value(ar.days[di], ar.goals[gi].id);
            shares.push(if is_finite(gval) && gval > 0.0 { kui_ui::clamp01(v / gval) } else { 0.0 });
            gi += 1;
        }
        let mini = paint_mini_rings(ui, 30.0, colors, shares, p.ink, dark);
        let is_sel = cur_day == di;
        let bdr = if is_sel {
            if dark { kui_ui::hsla(0.0, 0.0, 1.0, 0.08) } else { p.line }
        } else {
            kui_ui::transparent_black()
        };
        var lbl_el = kui_ui::text_el(ui, ar.days[di].label)
            .text_size(12.0)
            .line_height(16.8)
            .text_color(if is_sel || ui.is_hovered(deid) { p.ink } else { p.secondary })
            .whitespace_nowrap();
        if is_sel { lbl_el = lbl_el.font_medium(); }

        week = week.child(
            kui_ui::div(ui)
                .id_u64(deid)
                .role(kgpui::Role.RadioButton)
                .aria_label(ar.days[di].label)
                .aria_toggled(if is_sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(if is_sel { 0 } else { -1 })
                .flex_1()
                .min_w(38.0)
                .h(65.0)
                .pt(8.0)
                .pb(6.0)
                .rounded(r_surf)
                .border_1()
                .border_color(bdr)
                .bg(if is_sel { active_bg } else { kui_ui::transparent_black() })
                .cursor_pointer()
                .flex_col()
                .items_center()
                .gap(4.0)
                .child(mini)
                .child(lbl_el),
        );
        di += 1;
    }

    // Body gap(28.0) in both compact and desktop modes
    var body = if compact {
        kui_ui::div(ui).w_full().flex_col().items_center().justify_center().gap(28.0)
    } else {
        kui_ui::div(ui).w_full().flex_row().items_center().justify_center().gap(28.0)
    };
    body = body.child(visual).child(legend);

    var root = kui_ui::div(ui)
        .id_u64(root_eid)
        .role(kgpui::Role.Group)
        .aria_label(ar.title)
        .relative()
        .w_full()
        .max_w(608.0)
        .flex_col()
        .gap(20.0);
    if ar.surface {
        root = root
            .p(16.0)
            .rounded(r_surf)
            .bg(p.panel)
            .border_1()
            .border_color(p.line)
            .child(
                kui_ui::text_el(ui, ar.title)
                    .text_size(15.0)
                    .line_height(20.0)
                    .font_semibold()
                    .text_color(p.ink),
            );
    }
    root = root.child(body).child(week);
    if nd == 0 {
        root = root.child(
            kui_ui::text_el(ui, kui::tr(ui, "No activity yet", "暂无活动数据"))
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.secondary),
        );
    }
    root
}

fn render_stateful(ar: ActivityRings&, ui: kui_ui::Ui&) -> kui_ui::El {
    ar.last_day_changed.emitted = false;
    var d = ar.day;
    let out = render(ar, ui, d);
    if d != ar.day {
        ar.set_day(d);
    }
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let state_eid = kui_ui::eid_hash("activity-rings-demo-state");

    var sel_day: i64 = 6;
    {
        let st .= ui.state_of(state_eid);
        if !st.initialized {
            st.initialized = true;
            st.int_val = 6;
        }
        sel_day = st.int_val;
    }

    let b0_eid = kui_ui::eid_hash("activity-log-0");
    let b1_eid = kui_ui::eid_hash("activity-log-1");
    let b2_eid = kui_ui::eid_hash("activity-log-2");
    let reset_eid = kui_ui::eid_hash("activity-reset");

    let reset_clicked = key_activates(ui, reset_eid);
    let inc0 = key_activates(ui, b0_eid);
    let inc1 = key_activates(ui, b1_eid);
    let inc2 = key_activates(ui, b2_eid);

    let day_ids: const u8[:][7] = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"];
    let day_en: const u8[:][7] = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
    let day_zh: const u8[:][7] = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"];
    let base_v0: f32[7] = [180.0, 120.0, 180.0, 165.0, 95.0, 60.0, 130.0];
    let base_v1: f32[7] = [1200.0, 860.0, 1200.0, 1190.0, 540.0, 300.0, 940.0];
    let base_v2: f32[7] = [32.0, 40.0, 18.0, 40.0, 26.0, 40.0, 22.0];

    let day_bonus_base = kui_ui::eid_child(state_eid, "bonus");
    var days: ActivityDay[..14] = [];
    var di: i64 = 0;
    while di < 7 {
        let beid0 = kui_ui::eid_index(day_bonus_base, di * 2);
        let beid1 = kui_ui::eid_index(day_bonus_base, di * 2 + 1);
        var add0: f32 = 0.0;
        var add1: f32 = 0.0;
        var add2: f32 = 0.0;
        {
            let s0 .= ui.state_of(beid0);
            if reset_clicked { s0.float_val = 0.0; s0.float_val2 = 0.0; }
            if di == sel_day {
                if inc0 { s0.float_val = s0.float_val + 25.0; }
                if inc1 { s0.float_val2 = s0.float_val2 + 250.0; }
            }
            add0 = s0.float_val;
            add1 = s0.float_val2;
        }
        {
            let s1 .= ui.state_of(beid1);
            if reset_clicked { s1.float_val = 0.0; }
            if di == sel_day && inc2 { s1.float_val = s1.float_val + 10.0; }
            add2 = s1.float_val;
        }
        days.push(day(
            day_ids[di],
            kui::tr(ui, day_en[di], day_zh[di]),
            base_v0[di] + add0,
            base_v1[di] + add1,
            base_v2[di] + add2,
        ));
        di += 1;
    }

    var goals: ActivityGoal[..4] = [];
    goals.push(goal("deep", kui::tr(ui, "Deep work", "深度工作"), 180.0, kui::tr(ui, "min", "分钟"), kui_ui::rgb(0x6572e4)));
    goals.push(goal("writing", kui::tr(ui, "Writing", "写作"), 1200.0, kui::tr(ui, "words", "字"), kui_ui::rgb(0xeb992e)));
    goals.push(goal("reading", kui::tr(ui, "Reading", "阅读"), 40.0, kui::tr(ui, "pages", "页"), kui_ui::rgb(0x5da37f)));

    let ar = new("activity-rings", kui::tr(ui, "Activity rings", "活动圆环"), goals, days, false);
    let chart_el = render(ar, ui, sel_day);

    {
        let st .= ui.state_of(state_eid);
        st.int_val = sel_day;
    }

    let controls = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .justify_center()
        .gap(6.0)
        .child(
            kui_ui::div(ui)
                .id_u64(b0_eid)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "25 min", "25 分钟"))
                .tab_index(0)
                .flex_none()
                .h(32.0)
                .px_pad(10.0)
                .rounded(r_surf)
                .border_1()
                .border_color(p.line)
                .bg(if ui.is_hovered(b0_eid) { p.hover } else { p.panel })
                .cursor_pointer()
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(kui::glyph_icon(ui, kui::Glyph.Clock, 13.0, p.secondary))
                .child(kui_ui::text_el(ui, kui::tr(ui, "25 min", "25 分钟")).text_size(12.5).text_color(p.ink).whitespace_nowrap()),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(b1_eid)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "250 words", "250 字"))
                .tab_index(0)
                .flex_none()
                .h(32.0)
                .px_pad(10.0)
                .rounded(r_surf)
                .border_1()
                .border_color(p.line)
                .bg(if ui.is_hovered(b1_eid) { p.hover } else { p.panel })
                .cursor_pointer()
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(kui::glyph_icon(ui, kui::Glyph.Edit, 13.0, p.secondary))
                .child(kui_ui::text_el(ui, kui::tr(ui, "250 words", "250 字")).text_size(12.5).text_color(p.ink).whitespace_nowrap()),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(b2_eid)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "10 pages", "10 页"))
                .tab_index(0)
                .flex_none()
                .h(32.0)
                .px_pad(10.0)
                .rounded(r_surf)
                .border_1()
                .border_color(p.line)
                .bg(if ui.is_hovered(b2_eid) { p.hover } else { p.panel })
                .cursor_pointer()
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(kui::glyph_icon(ui, kui::Glyph.Book, 13.0, p.secondary))
                .child(kui_ui::text_el(ui, kui::tr(ui, "10 pages", "10 页")).text_size(12.5).text_color(p.ink).whitespace_nowrap()),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(reset_eid)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Reset", "重置"))
                .tab_index(0)
                .flex_none()
                .size(32.0)
                .rounded(r_surf)
                .bg(if ui.is_hovered(reset_eid) { p.hover } else { kui_ui::transparent_black() })
                .cursor_pointer()
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::glyph_icon(ui, kui::Glyph.Undo, 14.0, p.secondary)),
        );

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(516.0)
                .flex_col()
                .gap(12.0)
                .child(chart_el)
                .child(controls),
        )
}
