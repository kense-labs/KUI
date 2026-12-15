// RadarChart — Interactive 3..=12 axis radial comparison chart with animated reveal/morph, gliding markers & tooltip, and focusable legend.
// Source-to-source pure-K port of KUI registry/src/components/radar_chart.rs & extra_story/charts.rs.

namespace kui_radar_chart;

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

enum LabelAnchor {
    Center,
    Start,
    End,
}

struct RadarAxis {
    id: const u8[:],
    label: const u8[:],
}

fn axis_new(id: const u8[:], label: const u8[:]) -> RadarAxis {
    RadarAxis { id: id, label: label }
}

struct RadarProfile {
    id: const u8[:],
    label: const u8[:],
    values: f32[..12] = [],
    color: kgpui::Hsla = kgpui::Hsla { .. },
}

fn profile_new(id: const u8[:], label: const u8[:], vals: const f32[:], color: kgpui::Hsla) -> RadarProfile {
    var out: f32[..12] = [];
    var i: i64 = 0;
    while i < vals.len && i < 12 {
        out.push(if is_finite(vals[i]) { kui_ui::clampf(vals[i], 0.0, 100.0) } else { 0.0 });
        i += 1;
    }
    RadarProfile { id: id, label: label, values: out, color: color }
}

fn profile_value(prof: const RadarProfile&, idx: i64) -> f32 {
    if idx < 0 || idx >= prof.values.len { return 0.0; }
    let v = prof.values[idx];
    if !is_finite(v) { return 0.0; }
    kui_ui::clampf(v, 0.0, 100.0)
}

struct RadarInspect {
    axis_id: const u8[:] = "",
    axis_idx: i64 = -1,
}

struct RadarChart {
    id_str: const u8[:],
    title: const u8[:],
    meta: const u8[:] = "",
    rival_idx: i64 = 0,
    focused_profile: i64 = -1,
    pinned_axis: i64 = -1,
    key_cursor: bool = false,
    visible: bool = true,
    has_inspect: bool = false,
    last_inspect: RadarInspect = RadarInspect {},
}

fn new(id: const u8[:], title: const u8[:], meta: const u8[:] = "") -> RadarChart {
    RadarChart {
        id_str: id,
        title: title,
        meta: meta,
        rival_idx: 0,
        focused_profile: -1,
        pinned_axis: -1,
        key_cursor: false,
        visible: true,
        has_inspect: false,
        last_inspect: RadarInspect {},
    }
}

fn with_meta(rc: RadarChart, meta: const u8[:]) -> RadarChart { RadarChart { meta: meta, ..rc } }
fn set_meta(rc: RadarChart&, meta: const u8[:]) { rc.meta = meta; }
fn set_visible(rc: RadarChart&, visible: bool) { rc.visible = visible; }

fn radar_metrics(stage_w_in: f32) -> f32, f32 {
    let stage_w: f32 = if stage_w_in > 1.0 { stage_w_in } else { 320.0 };
    let size = max(96.0, min(448.0, stage_w));
    let max_r = max(8.0, size * 0.5 - 64.0);
    return size, max_r;
}

fn axis_angle(i: i64, n: i64) -> f32 {
    i * TAU / max(1, n)
}

fn stage_point(cx: f32, cy: f32, i: i64, n: i64, r: f32) -> f32, f32 {
    let a = axis_angle(i, n);
    return cx + sin(a) * r, cy - cos(a) * r;
}

fn label_anchor(i: i64, n: i64) -> LabelAnchor {
    let sa = sin(axis_angle(i, n));
    if abs(sa) < 0.25 { return LabelAnchor.Center; }
    if sa > 0.0 { return LabelAnchor.Start; }
    LabelAnchor.End
}

fn label_box(stage_w: f32, max_r: f32, i: i64, n: i64) -> f32, f32 {
    let a = axis_angle(i, n);
    let x = stage_w * 0.5 + sin(a) * (max_r + 10.0);
    match label_anchor(i, n) {
        Center => { return x - 48.0, 96.0; },
        Start => { return x, 72.0; },
        End => { return x - 72.0, 72.0; },
    }
}

fn tooltip_anchor(stage_w: f32, size: f32, max_r: f32, i: i64, n: i64, tip_w: f32, tip_h: f32) -> f32, f32 {
    let _, sy = stage_point(stage_w * 0.5, size * 0.5, i, n, max_r);
    let lx, lw = label_box(stage_w, max_r, i, n);
    var tx = lx + lw + 12.0;
    if tx + tip_w > stage_w - 8.0 {
        tx = lx - 12.0 - tip_w;
    }
    tx = max(8.0, min(max(8.0, stage_w - tip_w - 8.0), tx));
    let ty = max(8.0, min(max(8.0, size - tip_h - 8.0), sy - 12.0 - tip_h * 0.5));
    return tx, ty;
}

fn axis_at(b: kui_ui::Bounds, px: f32, py: f32, n: i64) -> i64 {
    if n < 3 || b.size.width <= 1.0 || b.size.height <= 1.0 { return -1; }
    let size, max_r = radar_metrics(b.size.width);
    let cx = b.size.width * 0.5;
    let cy = size * 0.5;
    let dx = (px - b.origin.x) - cx;
    let dy = (py - b.origin.y) - cy;
    let dist = sqrt(dx * dx + dy * dy);
    if dist < 8.0 || dist > max_r + 25.0 { return -1; }
    var ang = atan2(dx, -dy);
    if ang < 0.0 { ang += TAU; }
    (round((ang / (TAU)) * (n)) as i64) % n
}

fn tip_size(profiles: const RadarProfile[:]) -> f32, f32 {
    let rows = max(1, profiles.len);
    var longest: i64 = 0;
    var i: i64 = 0;
    while i < profiles.len {
        if profiles[i].label.len > longest { longest = profiles[i].label.len; }
        i += 1;
    }
    let w = max(164.0, min(240.0, 24.0 + 10.0 + 8.0 + (longest as f32) * 7.2 + 8.0 + 34.0 + 31.0));
    let h = 44.0 + (rows as f32) * 20.0 + 2.0;
    return w, h;
}

fn minus_number(diff: f32) -> u8[>..] {
    let v = round(diff) as i64;
    if v < 0 { return str("−", -v); }
    str(v)
}

fn format_minus_diff(diff: f32) -> u8[>..] {
    minus_number(diff)
}

fn intersects_viewport(b: kui_ui::Bounds, vp_w: f32, vp_h: f32) -> bool {
    b.size.width > 0.0
        && b.size.height > 0.0
        && b.origin.x < vp_w
        && b.origin.y < vp_h
        && b.origin.x + b.size.width > 0.0
        && b.origin.y + b.size.height > 0.0
}

fn render_radar(
    rc: RadarChart&,
    ui: kui_ui::Ui&,
    axes: const RadarAxis[:],
    profiles: const RadarProfile[:],
    rivals: const (const u8[:])[:],
) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let base = kui_ui::eid_hash(rc.id_str);
    let stage_id = kui_ui::eid_child(base, "stage");
    let anim_id = kui_ui::eid_child(base, "anim");
    let tip_id = kui_ui::eid_child(base, "tip");
    let prof_anim_base = kui_ui::eid_child(base, "prof");
    let mk_anim_base = kui_ui::eid_child(base, "mk");

    var ri: i64 = 0;
    while ri < rivals.len {
        let rid = kui_ui::eid_index(kui_ui::eid_child(base, "riv"), ri);
        let key_act = ui.is_focused(rid)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
        if ui.was_clicked(rid) || (key_act && !ui.was_clicked_keyboard(rid)) {
            rc.rival_idx = ri;
        }
        ri += 1;
    }

    var si: i64 = 0;
    while si < profiles.len {
        let kid = kui_ui::eid_index(kui_ui::eid_child(base, "key"), si);
        let key_act = ui.is_focused(kid)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
        if ui.was_clicked(kid) || (key_act && !ui.was_clicked_keyboard(kid)) {
            rc.focused_profile = if rc.focused_profile == si { -1 } else { si };
        }
        si += 1;
    }
    if rc.focused_profile >= profiles.len { rc.focused_profile = -1; }

    let n = min(12, axes.len);
    let empty = n < 3 || profiles.len == 0;
    let narrow_card = ui.viewport_w < 640.0;
    let pad_x: f32 = if narrow_card { 16.0 } else { 24.0 };
    let pad_y: f32 = if narrow_card { 20.0 } else { 24.0 };

    let sb = ui.bounds_of(stage_id);
    let has_bounds = sb.size.width > 10.0 && sb.size.height > 10.0;
    let fallback_w = min(522.0 - pad_x * 2.0, max(160.0, ui.viewport_w - pad_x * 2.0 - 2.0));
    let stage_w: f32 = if has_bounds { min(fallback_w, sb.size.width) } else { fallback_w };
    let size, max_r = radar_metrics(stage_w);
    let cx = stage_w * 0.5;
    let cy = size * 0.5;

    // Stage keyboard navigation
    if !empty && ui.is_focused(stage_id) {
        if ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight") || ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown") {
            rc.pinned_axis = if rc.pinned_axis < 0 { 0 } else { (rc.pinned_axis + 1) % n };
            rc.key_cursor = true;
        } else if ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft") || ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp") {
            rc.pinned_axis = if rc.pinned_axis < 0 { n - 1 } else { (rc.pinned_axis + n - 1) % n };
            rc.key_cursor = true;
        } else if ui.key_pressed_named("Home") {
            rc.pinned_axis = 0;
            rc.key_cursor = true;
        } else if ui.key_pressed_named("End") {
            rc.pinned_axis = n - 1;
            rc.key_cursor = true;
        } else if ui.key_pressed_named("Escape") {
            rc.pinned_axis = -1;
            rc.key_cursor = false;
        }
    }

    var hovered_axis: i64 = -1;
    var ai: i64 = 0;
    while ai < n {
        let aid = kui_ui::eid_index(kui_ui::eid_child(base, "ax"), ai);
        if ui.is_hovered(aid) {
            hovered_axis = ai;
            rc.key_cursor = false;
        }
        if ui.was_clicked(aid) {
            rc.pinned_axis = if rc.pinned_axis == ai { -1 } else { ai };
            rc.key_cursor = false;
        }
        ai += 1;
    }

    if !empty && has_bounds && (ui.is_hovered(stage_id) || ui.was_clicked(stage_id)) {
        let hit = axis_at(sb, ui.mouse_pos.x, ui.mouse_pos.y, n);
        if hit >= 0 {
            if ui.was_clicked(stage_id) {
                rc.pinned_axis = if rc.pinned_axis == hit { -1 } else { hit };
                rc.key_cursor = false;
            } else if hovered_axis < 0 {
                hovered_axis = hit;
                if ui.has_mouse_move() { rc.key_cursor = false; }
            }
        }
    }
    if rc.pinned_axis >= n { rc.pinned_axis = -1; }
    let active_axis = if hovered_axis >= 0 { hovered_axis } else { rc.pinned_axis };

    if active_axis >= 0 && active_axis < n {
        rc.has_inspect = true;
        rc.last_inspect = RadarInspect { axis_id: axes[active_axis].id, axis_idx: active_axis };
    }

    // Viewport reveal, focus_mix, axis_dim, marker_shown, tip_shown slides
    let on_screen = rc.visible && (!has_bounds || intersects_viewport(sb, ui.viewport_w, ui.viewport_h));
    var moving = false;
    var reveal_v: f32 = 1.0;
    var focus_mix: f32 = 0.0;
    var axis_dim: f32 = 0.0;
    var marker_shown: f32 = 0.0;
    var tip_shown: f32 = 0.0;
    var resized = false;
    {
        let ast .= ui.state_of(anim_id);
        if !ast.initialized {
            ast.initialized = true;
            ast.primary_slide.reset(0.0);
            ast.secondary_slide.reset(0.0);
            ast.hover_slide.reset(0.0);
            ast.press_slide.reset(0.0);
            ast.bg_hover_slide.reset(0.0);
            ast.bool_val = false;
            ast.float_val = cx;
            ast.float_val2 = cy;
        }
        if abs(ast.float_val - cx) > 0.5 || abs(ast.float_val2 - cy) > 0.5 {
            resized = true;
            ast.float_val = cx;
            ast.float_val2 = cy;
        }
        if on_screen && !ast.bool_val {
            ast.bool_val = true;
            ast.primary_slide.duration(1.0, 0.90, rm);
        }
        ast.secondary_slide.duration(if rc.focused_profile >= 0 { 1.0 } else { 0.0 }, 0.16, rm);
        ast.hover_slide.duration(if active_axis >= 0 { 1.0 } else { 0.0 }, 0.16, rm);
        ast.press_slide.duration(if active_axis >= 0 { 1.0 } else { 0.0 }, 0.16, rm);
        ast.bg_hover_slide.duration(if active_axis >= 0 { 1.0 } else { 0.0 }, 0.16, rm);

        let rv, ract = ast.primary_slide.value(rm);
        let fv, fact = ast.secondary_slide.value(rm);
        let dv, dact = ast.hover_slide.value(rm);
        let mv, mact = ast.press_slide.value(rm);
        let tv, tact = ast.bg_hover_slide.value(rm);
        reveal_v = if rm { 1.0 } else { kui_ui::clamp01(rv) };
        focus_mix = kui_ui::clamp01(fv);
        axis_dim = kui_ui::clamp01(dv);
        marker_shown = kui_ui::clamp01(mv);
        tip_shown = kui_ui::clamp01(tv);
        if ract || fact || dact || mact || tact { moving = true; }
    }

    // Per-profile per-axis value morphing slides (0.45s, keyed by profile ID hash)
    var animated_vals: f32[>..] = [];
    var pi_v: i64 = 0;
    while pi_v < profiles.len {
        let ph = kui_ui::eid_hash(profiles[pi_v].id);
        let p_key = kui_ui::eid_index(prof_anim_base, ph as i64);
        var ax_i: i64 = 0;
        while ax_i < n {
            let target_v = profile_value(profiles[pi_v], ax_i);
            let s_eid = kui_ui::eid_index(p_key, ax_i);
            var cur_v = target_v;
            {
                let vst .= ui.state_of(s_eid);
                if !vst.initialized {
                    vst.initialized = true;
                    vst.primary_slide.reset(target_v);
                } else {
                    vst.primary_slide.duration(target_v, 0.45, rm);
                }
                let sv, sact = vst.primary_slide.value(rm);
                cur_v = sv;
                if sact { moving = true; }
            }
            animated_vals.push(cur_v);
            ax_i += 1;
        }
        pi_v += 1;
    }

    // Tooltip & marker gliding slides (0.16s, snapping on first inspect or resize)
    let tip_w, tip_h = tip_size(profiles);
    var tip_x: f32 = 8.0;
    var tip_y: f32 = 8.0;
    var tip_axis: i64 = active_axis;
    {
        let tst .= ui.state_of(tip_id);
        if !tst.initialized {
            tst.initialized = true;
            tst.int_val = -1;
        }
        if active_axis >= 0 && active_axis < n {
            let tx, ty = tooltip_anchor(stage_w, size, max_r, active_axis, n, tip_w, tip_h);
            let snap = tst.int_val < 0 || resized;
            if snap {
                tst.primary_slide.reset(tx);
                tst.secondary_slide.reset(ty);
            } else {
                tst.primary_slide.duration(tx, 0.16, rm);
                tst.secondary_slide.duration(ty, 0.16, rm);
            }
            tst.int_val = active_axis;
        }
        tip_axis = tst.int_val;
        let gx, gxm = tst.primary_slide.value(rm);
        let gy, gym = tst.secondary_slide.value(rm);
        tip_x = gx;
        tip_y = gy;
        if gxm || gym { moving = true; }
    }

    // Build GPU vector polygon grid, spokes, profiles, and gliding markers
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    if !empty {
        // 4 concentric rings (25 / 50 / 75 / 100) scaled by reveal
        var level: i64 = 1;
        while level <= 4 {
            let r_lvl = max_r * ((level) / 4.0) * reveal_v;
            pb.reset();
            var i: i64 = 0;
            while i < n {
                let px, py = stage_point(cx, cy, i, n, r_lvl);
                if i == 0 { pb.move_to(kui_ui::point(px, py)); } else { pb.line_to(kui_ui::point(px, py)); }
                i += 1;
            }
            pb.close();
            pb.stroke_into(dl, 1.0, p.line, false);
            level += 1;
        }

        // Spokes (active spoke is 1.0px matching Rust)
        var i_sp: i64 = 0;
        while i_sp < n {
            let ex, ey = stage_point(cx, cy, i_sp, n, max_r * reveal_v);
            let sc = if active_axis == i_sp { p.ink.opacity(0.45) } else { p.line };
            pb.reset();
            pb.move_to(kui_ui::point(cx, cy));
            pb.line_to(kui_ui::point(ex, ey));
            pb.stroke_into(dl, 1.0, sc, false);
            i_sp += 1;
        }

        // Profiles (fill 0.12 / 0.06, focused 0.20, dim = 1 - 0.78*focus_mix)
        var slot: i64 = 0;
        while slot < profiles.len {
            let prof = profiles[slot];
            let is_on = rc.focused_profile == slot;
            let base_fill: f32 = if slot == 0 { 0.12 } else { 0.06 };
            let fill_a: f32 = if is_on { base_fill + (0.20 - base_fill) * focus_mix } else { base_fill };
            let dim: f32 = if rc.focused_profile >= 0 && !is_on { 1.0 - 0.78 * focus_mix } else { 1.0 };

            pb.reset();
            var i_p: i64 = 0;
            while i_p < n {
                let val = animated_vals[slot * n + i_p];
                let px, py = stage_point(cx, cy, i_p, n, max_r * (val / 100.0) * reveal_v);
                if i_p == 0 { pb.move_to(kui_ui::point(px, py)); } else { pb.line_to(kui_ui::point(px, py)); }
                i_p += 1;
            }
            pb.close();
            pb.fill_into(dl, prof.color.opacity(fill_a * dim));

            pb.reset();
            var i_s: i64 = 0;
            while i_s < n {
                let val = animated_vals[slot * n + i_s];
                let px, py = stage_point(cx, cy, i_s, n, max_r * (val / 100.0) * reveal_v);
                if i_s == 0 { pb.move_to(kui_ui::point(px, py)); } else { pb.line_to(kui_ui::point(px, py)); }
                i_s += 1;
            }
            pb.close();
            pb.stroke_into(dl, 2.0, prof.color.opacity(dim), true);
            slot += 1;
        }

        // Gliding markers on active axis (5.5px panel halo + 4.5px inner dot)
        if marker_shown > 0.01 && tip_axis >= 0 && tip_axis < n {
            var mslot: i64 = 0;
            while mslot < profiles.len {
                let prof = profiles[mslot];
                let val = animated_vals[mslot * n + tip_axis];
                let tx, ty = stage_point(cx, cy, tip_axis, n, max_r * (val / 100.0) * reveal_v);
                let meid = kui_ui::eid_index(mk_anim_base, mslot);
                var mx = tx;
                var my = ty;
                {
                    let mst .= ui.state_of(meid);
                    if !mst.initialized || resized || (active_axis >= 0 && marker_shown < 0.05) {
                        mst.initialized = true;
                        mst.primary_slide.reset(tx);
                        mst.secondary_slide.reset(ty);
                    } else if active_axis >= 0 {
                        mst.primary_slide.duration(tx, 0.16, rm);
                        mst.secondary_slide.duration(ty, 0.16, rm);
                    }
                    let vx, vxm = mst.primary_slide.value(rm);
                    let vy, vym = mst.secondary_slide.value(rm);
                    mx = vx;
                    my = vy;
                    if vxm || vym { moving = true; }
                }
                pb.reset();
                pb.add_circle(mx, my, 5.5, 14);
                pb.fill_into(dl, p.panel.opacity(marker_shown));
                pb.reset();
                pb.add_circle(mx, my, 4.5, 14);
                pb.fill_into(dl, prof.color.opacity(marker_shown));
                mslot += 1;
            }
        }
    }

    if moving && on_screen {
        ui.request_animation_frame();
    }

    // Build descriptive stage aria_label with profile names + arrow instructions
    var prof_names: u8[>..] = [];
    var pni: i64 = 0;
    while pni < profiles.len {
        if pni > 0 { prof_names.append(", "); }
        prof_names.append(profiles[pni].label);
        pni += 1;
    }
    let stage_aria: u8[>..] = if is_zh {
        str(rc.title, "：", prof_names, "。使用方向键检查各维度")
    } else {
        str(rc.title, ": ", prof_names, ". Use arrow keys to inspect axes")
    };

    var stage = kui_ui::div(ui)
        .id_u64(stage_id)
        .role(kgpui::Role.Group)
        .aria_label(stage_aria)
        .tab_index(if empty { -1 } else { 0 })
        .focus_ring(p.focus)
        .relative()
        .w_full()
        .h(if empty { 200.0 } else { size })
        .cursor_pointer();

    if empty {
        stage = stage
            .flex_row()
            .items_center()
            .justify_center()
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "No data to compare yet", "暂无可比较的数据"))
                    .text_size(14.0)
                    .line_height(20.0)
                    .text_color(p.faint),
            );
    } else {
        stage = stage.child(kui_ui::canvas_el(ui, stage_w, size, dl.vertices).absolute().left(0.0).top(0.0));

        // Spoke-end axis labels using exact label_box & max_r + 10/12
        var li_a: i64 = 0;
        while li_a < n {
            let aid = kui_ui::eid_index(kui_ui::eid_child(base, "ax"), li_a);
            let ang = axis_angle(li_a, n);
            let lx, lw = label_box(stage_w, max_r, li_a, n);
            let ly = cy - cos(ang) * (max_r + 12.0);
            let anch = label_anchor(li_a, n);
            let on = active_axis == li_a;
            let op: f32 = if active_axis < 0 || on { 1.0 } else { 1.0 - 0.45 * axis_dim };

            var lbl_el = kui_ui::text_el(ui, axes[li_a].label)
                .text_size(12.0)
                .line_height(15.0)
                .text_color(if on { p.ink } else { p.secondary })
                .truncate();
            match anch {
                Center => { lbl_el = lbl_el.text_center(); },
                End => { lbl_el = lbl_el.text_right(); },
                _ => {},
            }

            stage = stage.child(
                kui_ui::div(ui)
                    .id_u64(aid)
                    .absolute()
                    .left(max(0.0, min(max(0.0, stage_w - lw), lx)))
                    .top(max(0.0, min(max(0.0, size - 16.0), ly - 7.5)))
                    .w(lw)
                    .overflow_hidden()
                    .opacity(op)
                    .cursor_pointer()
                    .child(lbl_el),
            );
            li_a += 1;
        }

        // Gliding inspection tooltip
        if tip_shown > 0.01 && tip_axis >= 0 && tip_axis < n {
            var order: i64[>..] = [];
            var os: i64 = 0;
            while os < profiles.len {
                order.push(os);
                os += 1;
            }
            var oa: i64 = 0;
            while oa < order.len {
                var ob = oa + 1;
                while ob < order.len {
                    if profile_value(profiles[order[ob]], tip_axis) > profile_value(profiles[order[oa]], tip_axis) {
                        let tmp = order[oa];
                        order[oa] = order[ob];
                        order[ob] = tmp;
                    }
                    ob += 1;
                }
                oa += 1;
            }
            let best_v = profile_value(profiles[order[0]], tip_axis);
            var tip = kui_ui::div(ui)
                .absolute()
                .left(tip_x)
                .top(tip_y)
                .w(tip_w)
                .px_pad(12.0)
                .py_pad(10.0)
                .rounded(14.0)
                .bg(p.tray)
                .border_1()
                .border_color(p.line)
                .shadow_lg()
                .opacity(tip_shown)
                .flex_col()
                .gap(2.0)
                .child(
                    kui_ui::text_el(ui, axes[tip_axis].label)
                        .text_size(12.0)
                        .line_height(20.0)
                        .text_color(p.secondary)
                        .whitespace_nowrap(),
                );

            var rk: i64 = 0;
            while rk < order.len {
                let slot = order[rk];
                let prof = profiles[slot];
                let val = profile_value(prof, tip_axis);
                let gap_str: u8[>..] = if rk > 0 { minus_number(val - best_v) } else { str("") };
                tip = tip.child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .gap(8.0)
                        .child(kui_ui::div(ui).w(10.0).h(2.5).rounded(2.0).bg(prof.color).flex_none())
                        .child(
                            kui_ui::text_el(ui, prof.label)
                                .flex_1()
                                .min_w(0.0)
                                .text_size(14.0)
                                .line_height(20.0)
                                .text_color(p.secondary)
                                .truncate(),
                        )
                        .child(
                            kui_ui::text_el(ui, str(round(val) as i64))
                                .flex_none()
                                .text_size(14.0)
                                .line_height(20.0)
                                .font_medium()
                                .text_color(p.ink)
                                .whitespace_nowrap(),
                        )
                        .child(
                            kui_ui::text_el(ui, gap_str)
                                .flex_none()
                                .min_w(31.0)
                                .text_right()
                                .text_size(12.0)
                                .line_height(16.0)
                                .text_color(p.faint)
                                .whitespace_nowrap(),
                        ),
                );
                rk += 1;
            }
            stage = stage.child(tip);
        }
    }

    // Legend keys toggle focus on one profile
    var legend = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_center()
        .gap_x(4.0)
        .gap_y(2.0);
    var lslot: i64 = 0;
    while lslot < profiles.len {
        let kid = kui_ui::eid_index(kui_ui::eid_child(base, "key"), lslot);
        let pressed = rc.focused_profile == lslot;
        let hov = ui.is_hovered(kid);
        let dimmed = rc.focused_profile >= 0 && !pressed;
        legend = legend.child(
            kui_ui::div(ui)
                .id_u64(kid)
                .role(kgpui::Role.Button)
                .aria_label(profiles[lslot].label)
                .aria_toggled(if pressed { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(0)
                .focus_ring(p.focus)
                .flex_none()
                .h(32.0)
                .px_pad(10.0)
                .rounded_full()
                .bg(if pressed { p.ink.opacity(0.05) } else { kgpui::transparent_black() })
                .opacity(if dimmed { 0.5 } else { 1.0 })
                .flex_row()
                .items_center()
                .gap(8.0)
                .cursor_pointer()
                .child(kui_ui::div(ui).w(14.0).h(2.5).rounded(2.0).bg(profiles[lslot].color).flex_none())
                .child(
                    kui_ui::text_el(ui, profiles[lslot].label)
                        .text_size(14.0)
                        .line_height(20.0)
                        .text_color(if pressed || hov { p.ink } else { p.secondary })
                        .whitespace_nowrap(),
                ),
        );
        lslot += 1;
    }

    var heading = kui_ui::div(ui)
        .flex_col()
        .gap(2.0)
        .child(
            kui_ui::text_el(ui, rc.title)
                .text_size(16.0)
                .line_height(22.0)
                .font_medium()
                .text_color(p.ink)
                .truncate(),
        );
    if rc.meta.len > 0 {
        heading = heading.child(
            kui_ui::text_el(ui, rc.meta)
                .text_size(14.0)
                .line_height(20.0)
                .text_color(p.faint)
                .truncate(),
        );
    }

    var hdr_col = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_start()
        .gap(12.0)
        .child(heading);

    if rivals.len > 0 {
        let track_bg = if dark { p.tray } else { p.stage };
        var rival_bar = kui_ui::div(ui)
            .role(kgpui::Role.RadioGroup)
            .flex_none()
            .p(3.0)
            .rounded(rad)
            .bg(track_bg)
            .border_1()
            .border_color(p.line)
            .flex_row()
            .flex_wrap()
            .items_center()
            .gap(2.0);
        var rvi: i64 = 0;
        while rvi < rivals.len {
            let rid = kui_ui::eid_index(kui_ui::eid_child(base, "riv"), rvi);
            let sel = rc.rival_idx == rvi;
            rival_bar = rival_bar.child(
                kui_ui::div(ui)
                    .id_u64(rid)
                    .role(kgpui::Role.RadioButton)
                    .aria_label(rivals[rvi])
                    .checked(sel)
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .flex_none()
                    .h(26.0)
                    .px_pad(10.0)
                    .rounded(max(4.0, rad - 2.0))
                    .bg(if sel { p.panel } else { kgpui::transparent_black() })
                    .hover_bg(if sel { p.panel } else { p.hover })
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .child(
                        kui_ui::text_el(ui, rivals[rvi])
                            .text_size(12.5)
                            .font_medium()
                            .text_color(if sel { p.ink } else { p.secondary })
                            .whitespace_nowrap(),
                    ),
            );
            rvi += 1;
        }
        hdr_col = hdr_col.child(rival_bar);
    }

    kui_ui::div(ui)
        .w_full()
        .max_w(522.0)
        .px_pad(pad_x)
        .py_pad(pad_y)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .items_center()
        .gap(24.0)
        .child(hdr_col)
        .child(stage)
        .child(legend)
}

fn render_radar_pure(
    rc: RadarChart&,
    ui: kui_ui::Ui&,
    axes: const RadarAxis[:],
    profiles: const RadarProfile[:],
) -> kui_ui::El {
    var no_rivals: (const u8[:])[..1] = [];
    render_radar(rc, ui, axes, profiles, no_rivals)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:radar-chart");
    let base = kui_ui::eid_hash("radar-chart-demo");
    var rival: i64 = 0;
    var focused: i64 = -1;
    var pinned: i64 = -1;
    var key_cur = false;
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            rival = max(0, min(2, r.int_val & 3));
            focused = ((r.int_val >> 2) & 3) - 1;
            pinned = ((r.int_val >> 4) & 15) - 1;
            key_cur = r.bool_val;
        }
    }

    // Handle rival selection BEFORE building profiles (fixes 1-frame stale render bug).
    var rvi: i64 = 0;
    while rvi < 3 {
        let rid = kui_ui::eid_index(kui_ui::eid_child(base, "riv"), rvi);
        let key_act = ui.is_focused(rid)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
        if ui.was_clicked(rid) || (key_act && !ui.was_clicked_keyboard(rid)) {
            rival = rvi;
        }
        rvi += 1;
    }

    let axes: RadarAxis[6] = [
        axis_new("talent", kui::tr(ui, "Talent pool", "人才库")),
        axis_new("cost", kui::tr(ui, "Affordability", "成本")),
        axis_new("transit", kui::tr(ui, "Transit", "交通")),
        axis_new("time", kui::tr(ui, "Time zone fit", "时区契合")),
        axis_new("life", kui::tr(ui, "Quality of life", "生活质量")),
        axis_new("tax", kui::tr(ui, "Tax climate", "税务环境")),
    ];
    let rivals: (const u8[:])[3] = [
        kui::tr(ui, "Berlin", "柏林"),
        kui::tr(ui, "Toronto", "多伦多"),
        kui::tr(ui, "Austin", "奥斯汀"),
    ];
    let v_lisbon: f32[6] = [64.0, 78.0, 71.0, 88.0, 86.0, 66.0];
    let v_berlin: f32[6] = [86.0, 58.0, 92.0, 80.0, 78.0, 46.0];
    let v_toronto: f32[6] = [81.0, 42.0, 64.0, 72.0, 82.0, 55.0];
    let v_austin: f32[6] = [74.0, 54.0, 26.0, 60.0, 71.0, 84.0];

    let rival_vals = if rival == 1 { v_toronto } else if rival == 2 { v_austin } else { v_berlin };
    let profiles: RadarProfile[2] = [
        profile_new("baseline", kui::tr(ui, "Lisbon", "里斯本"), v_lisbon, kui_ui::rgb(0x55adff)),
        profile_new("rival", rivals[rival], rival_vals, kui_ui::rgb(0x9c37be)),
    ];

    var rc = new(
        "radar-chart-demo",
        kui::tr(ui, "Lisbon compared with", "里斯本对比"),
        kui::tr(ui, "Second office shortlist, scored out of 100", "第二办公室候选名单，满分 100 分"),
    );
    rc.rival_idx = rival;
    rc.focused_profile = focused;
    rc.pinned_axis = pinned;
    rc.key_cursor = key_cur;

    let el = render_radar(rc, ui, axes, profiles, rivals);
    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.bool_val = rc.key_cursor;
        r.int_val = (rc.rival_idx & 3) | (((rc.focused_profile + 1) & 3) << 2) | (((rc.pinned_axis + 1) & 15) << 4);
    }
    el
}
