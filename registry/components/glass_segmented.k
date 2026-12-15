// GlassSegmented — A translucent, single-selection control with a fluid elastic moving indicator,
// asymmetric drag velocity projection, full keyboard navigation (skipping disabled), icons & badges.
// Preserves full capsule (`radius.full`) chrome & exact `tests/all_components_test.k` contract.
// Source-to-source pure-K port of KUI registry/src/components/glass_segmented.rs & extra_story/inputs.rs.

namespace kui_glass_segmented;

import std;
import math;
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
import primitives.family;
import primitives.glyph;

struct GlassSegmentOption {
    value: const u8[:],
    label: const u8[:],
    icon: kui::Glyph = kui::Glyph.Check,
    has_icon: bool = false,
    badge: const u8[:] = "",
    disabled: bool = false,
}

struct GlassSegmentChanged {
    changed: bool = false,
    value: u8[..48] = [],
    index: i64 = -1,
}

fn make_changed(val: const u8[:], idx: i64) -> GlassSegmentChanged {
    var out = GlassSegmentChanged { changed: true, value: [], index: idx };
    let n = min(val.len, 48);
    if n > 0 { out.value.append(val[0..n]); }
    out
}

struct GlassSegmented {
    id_str: const u8[:],
    label: const u8[:] = "Options",
    selected: i64 = 0,
    tall: bool = false, // false = 36px (small), true = 44px (regular)
    is_disabled: bool = false,
    // Direct drag velocity projection state
    dragging: bool = false,
    suppress_click: bool = false,
    drag_start_x: f32 = 0.0,
    drag_start_pos: f32 = 0.0,
    drag_velocity: f32 = 0.0,
    drag_last_t: f32 = 0.0,
    drag_last_pos: f32 = 0.0,
    drag_pos: f32 = 0.0,
    drag_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

// Preserved public contract used by tests/all_components_test.k:
//   var gs = kui_glass_segmented::new("gs1", 0, false);
//   let gs_el, changed = gs.render(ui, labels);
fn new(id: const u8[:], selected: i64 = 0, tall: bool = false) -> GlassSegmented {
    GlassSegmented {
        id_str: id,
        label: "Options",
        selected: selected,
        tall: tall,
        is_disabled: false,
        dragging: false,
        suppress_click: false,
        drag_start_x: 0.0,
        drag_start_pos: 0.0,
        drag_velocity: 0.0,
        drag_last_t: 0.0,
        drag_last_pos: 0.0,
        drag_clock: kui_ui::phase_clock_new(),
    }
}

fn with_disabled(gs: GlassSegmented, d: bool) -> GlassSegmented {
    GlassSegmented { is_disabled: d, ..gs }
}

fn with_label(gs: GlassSegmented, lbl: const u8[:]) -> GlassSegmented {
    GlassSegmented { label: lbl, ..gs }
}

fn with_small(gs: GlassSegmented, small: bool) -> GlassSegmented {
    GlassSegmented { tall: !small, ..gs }
}

fn with_value(gs: GlassSegmented, options: const GlassSegmentOption[:], val: const u8[:]) -> GlassSegmented {
    var out = gs;
    var i: i64 = 0;
    while i < options.len {
        if options[i].value == val { out.selected = i; break; }
        i += 1;
    }
    out
}

fn value(gs: const GlassSegmented&, options: const GlassSegmentOption[:]) -> const u8[:] {
    if gs.selected >= 0 && gs.selected < options.len { return options[gs.selected].value; }
    ""
}

fn set_value(gs: GlassSegmented&, options: const GlassSegmentOption[:], val: const u8[:]) {
    var i: i64 = 0;
    while i < options.len {
        if options[i].value == val { gs.selected = i; return; }
        i += 1;
    }
}

fn next_enabled(options: const GlassSegmentOption[:], from: i64, dir: i64) -> i64 {
    let n = options.len;
    if n == 0 { return -1; }
    var k: i64 = 1;
    while k <= n {
        let idx = ((from + dir * k) % n + n) % n;
        if !options[idx].disabled { return idx; }
        k += 1;
    }
    -1
}

fn edge_enabled(options: const GlassSegmentOption[:], from_end: bool) -> i64 {
    if from_end {
        var i = options.len - 1;
        while i >= 0 {
            if !options[i].disabled { return i; }
            i -= 1;
        }
    } else {
        var i: i64 = 0;
        while i < options.len {
            if !options[i].disabled { return i; }
            i += 1;
        }
    }
    -1
}

fn nearest_enabled(options: const GlassSegmentOption[:], pos: f32) -> i64 {
    var best: i64 = -1;
    var best_d: f32 = 999999.0;
    var i: i64 = 0;
    while i < options.len {
        if !options[i].disabled {
            let d = abs(i - pos);
            if d < best_d {
                best_d = d;
                best = i;
            }
        }
        i += 1;
    }
    best
}

fn render_options(gs: GlassSegmented&, ui: kui_ui::Ui&, options: const GlassSegmentOption[:]) -> kui_ui::El, GlassSegmentChanged {
    let p = kui::paint_get();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let full_r = kui::theme_global().tokens.radius.full;
    let base = kui_ui::eid_hash(gs.id_str);
    let h_px: f32 = if gs.tall { 44.0 } else { 36.0 };

    var ev = GlassSegmentChanged { changed: false, value: gs.value(options), index: gs.selected };
    let n = options.len;
    let count: f32 = max(1, n);
    let track_b = ui.bounds_of(base);

    // Ensure slides initialized before drag processing
    {
        let st .= ui.state_of(base);
        if !st.initialized {
            st.initialized = true;
            let tl: f32 = max(0, gs.selected);
            st.primary_slide = kui_ui::slide_snappy(tl);
            st.secondary_slide = kui_ui::slide_snappy(tl + 1.0);
        }
    }

    // Pointer drag of the selected pill + velocity projection & cancel rollback
    if !gs.is_disabled && n > 0 {
        var ei: i64 = 0;
        while ei < ui.events.len {
            let uev = ui.events[ei];
            if uev.kind == kui_ui::UiEventKind.MouseDown && uev.button == 1 {
                gs.suppress_click = false;
                if track_b.size.width > 8.0 && track_b.contains(kui_ui::point(uev.x, uev.y)) {
                    let at = floor((uev.x - track_b.origin.x) / track_b.size.width * count) as i64;
                    if at == gs.selected && at >= 0 && at < n && !options[at].disabled {
                        let st .= ui.state_of(base);
                        let start_l, _ = st.primary_slide.value(rm);
                        gs.dragging = true;
                        gs.drag_start_x = uev.x;
                        gs.drag_start_pos = start_l;
                        gs.drag_velocity = 0.0;
                        gs.drag_clock.restart(false);
                        gs.drag_last_t = 0.0;
                        gs.drag_last_pos = start_l;
                        gs.drag_pos = start_l;
                    }
                }
            } else if uev.kind == kui_ui::UiEventKind.MouseMove && gs.dragging && track_b.size.width > 8.0 {
                if abs(uev.x - gs.drag_start_x) > 4.0 { gs.suppress_click = true; }
                let target = kui_ui::clampf(
                    gs.drag_start_pos + (uev.x - gs.drag_start_x) / track_b.size.width * count,
                    0.0,
                    max(0.0, count - 1.0),
                );
                gs.drag_pos = target;
                let now_a = gs.drag_clock.age(false);
                let dt = now_a - gs.drag_last_t;
                if dt > 0.005 {
                    gs.drag_velocity = kui_ui::clampf((target - gs.drag_last_pos) / dt, -12.0, 12.0);
                    gs.drag_last_t = now_a;
                    gs.drag_last_pos = target;
                }
                let st .= ui.state_of(base);
                if rm {
                    st.primary_slide.reset(target);
                    st.secondary_slide.reset(target + 1.0);
                } else {
                    st.primary_slide.duration(target, if gs.drag_velocity >= 0.0 { 0.22 } else { 0.12 }, rm);
                    st.secondary_slide.duration(target + 1.0, if gs.drag_velocity >= 0.0 { 0.12 } else { 0.22 }, rm);
                }
            } else if ((uev.kind == kui_ui::UiEventKind.MouseUp && uev.button == 1) || uev.cancelled) && gs.dragging {
                gs.dragging = false;
                let projected = gs.drag_pos + (if uev.cancelled || rm { 0.0 } else { gs.drag_velocity * 0.12 });
                let pick = if uev.cancelled { gs.selected } else { nearest_enabled(options, projected) };
                if pick >= 0 && pick < n && pick != gs.selected {
                    gs.selected = pick;
                    ev = make_changed(options[pick].value, pick);
                }
            }
            ei += 1;
        }

        // Clicks on options (when not suppressed by a drag)
        if !gs.suppress_click {
            var i: i64 = 0;
            while i < n {
                let eid = kui_ui::eid_index(base, i);
                if !options[i].disabled && ui.was_clicked(eid) && gs.selected != i {
                    gs.selected = i;
                    ev = make_changed(options[i].value, i);
                }
                i += 1;
            }
        }

        // Full keyboard navigation (Left/Up, Right/Down wrapping skipping disabled, Home, End)
        var focused_any = false;
        var fi: i64 = 0;
        while fi < n {
            if ui.is_focused(kui_ui::eid_index(base, fi)) { focused_any = true; break; }
            fi += 1;
        }
        if focused_any {
            var ki: i64 = 0;
            while ki < ui.events.len {
                let kev = ui.events[ki];
                if kev.kind == kui_ui::UiEventKind.KeyDown {
                    let k = ui.event_key_name(kev);
                    var next_idx: i64 = -1;
                    if k == "Right" || k == "Down" { next_idx = next_enabled(options, gs.selected, 1); }
                    else if k == "Left" || k == "Up" { next_idx = next_enabled(options, gs.selected, -1); }
                    else if k == "Home" { next_idx = edge_enabled(options, false); }
                    else if k == "End" { next_idx = edge_enabled(options, true); }
                    if next_idx >= 0 && next_idx != gs.selected {
                        gs.selected = next_idx;
                        ui.set_focus(kui_ui::eid_index(base, next_idx), true);
                        ev = make_changed(options[next_idx].value, next_idx);
                    }
                }
                ki += 1;
            }
        }
    }

    let target_l: f32 = max(0, gs.selected);
    let target_r: f32 = target_l + 1.0;

    // Asymmetric leading/trailing spring creates the authentic liquid-glass stretch!
    var l_pos: f32 = target_l;
    var r_pos: f32 = target_r;
    {
        let st .= ui.state_of(base);
        if !gs.dragging {
            let cur_l, _ = st.primary_slide.value(rm);
            let forward = cur_l < target_l;
            st.primary_slide.duration(target_l, if forward { 0.50 } else { 0.26 }, rm);
            st.secondary_slide.duration(target_r, if forward { 0.26 } else { 0.50 }, rm);
        }
        let lv, la = st.primary_slide.value(rm);
        let rv, ra = st.secondary_slide.value(rm);
        l_pos = kui_ui::clampf(lv, 0.0, count);
        r_pos = kui_ui::clampf(rv, l_pos, count);
        if (la || ra) && !rm { ui.request_animation_frame(); }
    }

    let stretch = min(1.0, abs(r_pos - l_pos - 1.0));
    let inner_w = if track_b.size.width > 12.0 { track_b.size.width - 8.0 } else { 0.0 };
    let inner_h = h_px - 8.0;

    let glass_pill_bg = if dark {
        kgpui::white().opacity(0.10).blend(p.bright.opacity(0.30))
    } else {
        kgpui::white().opacity(0.82).blend(p.bright.opacity(0.14))
    };
    let glass_pill_border = kgpui::white().opacity(if dark { 0.16 } else { 0.90 });
    let track_shadow = kui_ui::box_shadow(
        kgpui::black().opacity(if dark { 0.45 } else { 0.20 }),
        kui_ui::point(0.0, if dark { 12.0 } else { 10.0 }),
        if dark { 32.0 } else { 28.0 },
    );

    var track = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.RadioGroup)
        .aria_label(gs.label)
        .relative().w_full()
        .p(4.0).h(h_px)
        .rounded(full_r)
        .border_1().border_color(if dark { kgpui::white().opacity(0.10) } else { p.ink.opacity(0.10) })
        .bg(p.panel.opacity(if dark { 0.52 } else { 0.58 }))
        .shadow(track_shadow)
        .overflow_hidden()
        .flex_row().items_center();

    if inner_w > 8.0 {
        let px_left = 4.0 + (l_pos / count) * inner_w;
        let px_w = max(0.1, (r_pos - l_pos)) / count * inner_w;
        let top_off = 4.0 + inner_h * stretch * 0.09;
        let h_eff = inner_h * (1.0 - stretch * 0.18);
        track = track.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, "indicator"))
                .absolute().left(px_left).top(top_off).w(px_w).h(h_eff)
                .rounded(full_r)
                .bg(glass_pill_bg)
                .border_1().border_color(glass_pill_border)
        );
    }

    var i: i64 = 0;
    while i < n {
        let opt = options[i];
        let eid = kui_ui::eid_index(base, i);
        let active = gs.selected == i;
        let opt_dis = gs.is_disabled || opt.disabled;
        let hovered = !opt_dis && ui.is_hovered(eid);
        let ink = if active {
            p.ink.blend(p.bright.opacity(0.70))
        } else if hovered {
            p.ink
        } else {
            p.secondary
        };

        var cell = kui_ui::div(ui)
            .id_u64(eid)
            .role(kgpui::Role.RadioButton)
            .aria_label(opt.label)
            .checked(active)
            .disabled(opt_dis)
            .tab_index(if active && !opt_dis { 0 } else { -1 })
            .flex_1().min_w(0.0).h(inner_h)
            .px_pad(if gs.tall { 16.0 } else { 12.0 })
            .rounded(full_r)
            .flex_row().items_center().justify_center().gap(6.0)
            .focus_ring(p.focus);

        if opt.has_icon {
            cell = cell.child(kui::glyph_icon(ui, opt.icon, 16.0, ink));
        }
        cell = cell.child(
            kui_ui::text_el(ui, opt.label)
                .text_size(if gs.tall { 14.0 } else { 12.0 })
                .font_medium().text_color(ink).whitespace_nowrap()
        );
        if opt.badge.len > 0 {
            cell = cell.child(
                kui_ui::div(ui)
                    .h(18.0).min_w(18.0).px_pad(5.0).rounded_full()
                    .bg(if dark { kgpui::white().opacity(0.14) } else { p.ink.opacity(0.09) })
                    .flex_row().items_center().justify_center()
                    .child(kui_ui::text_el(ui, opt.badge).text_size(12.0).font_medium().text_color(ink).whitespace_nowrap())
            );
        }
        if inner_w <= 8.0 && active {
            cell = cell.bg(glass_pill_bg).border_1().border_color(glass_pill_border);
        }
        if opt_dis { cell = cell.opacity(0.4).cursor_not_allowed(); }
        else { cell = cell.cursor_pointer(); }
        track = track.child(cell);
        i += 1;
    }

    return track, ev;
}

// Preserved overload for tests/all_components_test.k (`gs.render(ui, labels)`)
fn render(gs: GlassSegmented&, ui: kui_ui::Ui&, labels: const (const u8[:])[:]) -> kui_ui::El, bool {
    var opts: GlassSegmentOption[>..] = [];
    var i: i64 = 0;
    while i < labels.len {
        opts.push(GlassSegmentOption { value: labels[i], label: labels[i] });
        i += 1;
    }
    let el, ev = gs.render_options(ui, opts);
    return el, ev.changed;
}

// Painterly Lisbon coastal backdrop vector art for the 4 upstream GlassExample scenes.
fn scene_canvas(ui: kui_ui::Ui&, scene_idx: i64, w: f32, h: f32) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    if scene_idx == 0 {
        pb.add_rect(0.0, 0.0, w, h * 0.56);
        pb.fill_into(dl, kui_ui::rgb(0xdf8252));
        pb.reset();
        pb.add_circle(w * 0.72, h * 0.28, 34.0, 32);
        pb.fill_into(dl, kui_ui::rgb(0xfde68a).opacity(0.85));
        pb.reset();
        pb.add_rect(0.0, h * 0.54, w, h * 0.46);
        pb.fill_into(dl, kui_ui::rgb(0x3a4a63));
        pb.reset();
        pb.move_to(kgpui::Point { x: 0.0, y: h * 0.64 });
        pb.line_to(kgpui::Point { x: w * 0.18, y: h * 0.48 });
        pb.line_to(kgpui::Point { x: w * 0.36, y: h * 0.57 });
        pb.line_to(kgpui::Point { x: w * 0.58, y: h * 0.44 });
        pb.line_to(kgpui::Point { x: w * 0.78, y: h * 0.55 });
        pb.line_to(kgpui::Point { x: w, y: h * 0.46 });
        pb.line_to(kgpui::Point { x: w, y: h });
        pb.line_to(kgpui::Point { x: 0.0, y: h });
        pb.close();
        pb.fill_into(dl, kui_ui::rgb(0x8c3b2b));
    } else if scene_idx == 1 {
        pb.add_rect(0.0, 0.0, w, h);
        pb.fill_into(dl, kui_ui::rgb(0x3b4d61));
        pb.reset();
        pb.add_rect(0.0, h * 0.62, w, h * 0.38);
        pb.fill_into(dl, kui_ui::rgb(0x272a33));
        pb.reset();
        pb.add_rounded_rect(w * 0.28, h * 0.28, w * 0.44, h * 0.42, 14.0, 14.0);
        pb.fill_into(dl, kui_ui::rgb(0xeab308));
        pb.reset();
        pb.add_rounded_rect(w * 0.32, h * 0.34, w * 0.36, h * 0.18, 6.0, 6.0);
        pb.fill_into(dl, kui_ui::rgb(0x1f2937).opacity(0.85));
    } else if scene_idx == 2 {
        pb.add_rect(0.0, 0.0, w, h * 0.58);
        pb.fill_into(dl, kui_ui::rgb(0x283655));
        pb.reset();
        pb.add_rect(0.0, h * 0.58, w, h * 0.42);
        pb.fill_into(dl, kui_ui::rgb(0x18253d));
        pb.reset();
        pb.add_rect(0.0, h * 0.54, w, 6.0);
        pb.fill_into(dl, kui_ui::rgb(0xd1493f));
        pb.reset();
        pb.add_rect(w * 0.26, h * 0.22, 10.0, h * 0.44);
        pb.fill_into(dl, kui_ui::rgb(0xd1493f));
        pb.reset();
        pb.add_rect(w * 0.72, h * 0.22, 10.0, h * 0.44);
        pb.fill_into(dl, kui_ui::rgb(0xd1493f));
        pb.reset();
        pb.move_to(kgpui::Point { x: 0.0, y: h * 0.54 });
        pb.quad_to(kgpui::Point { x: w * 0.14, y: h * 0.46 }, kgpui::Point { x: w * 0.26, y: h * 0.24 });
        pb.quad_to(kgpui::Point { x: w * 0.50, y: h * 0.56 }, kgpui::Point { x: w * 0.72, y: h * 0.24 });
        pb.quad_to(kgpui::Point { x: w * 0.86, y: h * 0.46 }, kgpui::Point { x: w, y: h * 0.54 });
        pb.stroke_into(dl, 2.5, kui_ui::rgb(0xef6c60), true);
    } else {
        pb.add_rect(0.0, 0.0, w, h * 0.48);
        pb.fill_into(dl, kui_ui::rgb(0x52809c));
        pb.reset();
        pb.add_rect(0.0, h * 0.48, w, h * 0.52);
        pb.fill_into(dl, kui_ui::rgb(0x175676));
        pb.reset();
        pb.move_to(kgpui::Point { x: 0.0, y: h * 0.44 });
        pb.line_to(kgpui::Point { x: w * 0.34, y: h * 0.34 });
        pb.line_to(kgpui::Point { x: w * 0.52, y: h * 0.54 });
        pb.line_to(kgpui::Point { x: 0.0, y: h * 0.64 });
        pb.close();
        pb.fill_into(dl, kui_ui::rgb(0x2d4a53));
        pb.reset();
        pb.move_to(kgpui::Point { x: 0.0, y: h * 0.74 });
        pb.quad_to(kgpui::Point { x: w * 0.48, y: h * 0.66 }, kgpui::Point { x: w, y: h * 0.76 });
        pb.stroke_into(dl, 4.0, kgpui::white().opacity(0.45), true);
    }

    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

var g_gs_demo: GlassSegmented = GlassSegmented { id_str: "glass-seg-photo", .. };
var g_gs_prev_scene: i64 = 0;
var g_gs_fade: kui_ui::PhaseClock = kui_ui::PhaseClock {};

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;

    if ui.begin_demo("demo:glass-segmented", false) {
        g_gs_demo = new("glass-seg-photo", 0, true).with_label("Scene");
        g_gs_prev_scene = 0;
        g_gs_fade = kui_ui::phase_clock_new();
    }
    g_gs_demo.label = kui::tr(ui, "Scene", "场景");

    let prev_sel = g_gs_demo.selected;
    let opts: GlassSegmentOption[4] = [
        GlassSegmentOption { value: "alfama", label: kui::tr(ui, "Alfama", "老城") },
        GlassSegmentOption { value: "tram", label: kui::tr(ui, "Tram", "电车") },
        GlassSegmentOption { value: "bridge", label: kui::tr(ui, "Bridge", "大桥") },
        GlassSegmentOption { value: "coast", label: kui::tr(ui, "Coast", "海岸") },
    ];
    let control_el, ev = g_gs_demo.render_options(ui, opts);
    if ev.changed {
        g_gs_prev_scene = prev_sel;
        g_gs_fade.restart(rm);
    }

    let age, fading = g_gs_fade.time(0.25, rm);
    let alpha = if fading { kui_ui::ease(age / 0.25) } else { 1.0 };
    if fading && !rm { ui.request_animation_frame(); }

    let titles: (const u8[:])[4] = [
        kui::tr(ui, "Alfama at sunset", "日落下的老城"),
        kui::tr(ui, "Tram through Graça", "驶过山城的电车"),
        kui::tr(ui, "Across the Tagus", "跨越塔霍河"),
        kui::tr(ui, "Atlantic coast", "大西洋海岸"),
    ];
    let cur = max(0, min(3, g_gs_demo.selected));
    let prev = max(0, min(3, g_gs_prev_scene));
    let card_w = min(554.0, max(280.0, ui.viewport_w - 32.0));
    let card_h: f32 = if ui.viewport_w < 460.0 { 340.0 } else { 420.0 };

    var bg_stack = kui_ui::div(ui).absolute().inset_0();
    if fading && prev != cur {
        bg_stack = bg_stack.child(kui_ui::div(ui).absolute().inset_0().child(scene_canvas(ui, prev, card_w, card_h)));
    }
    bg_stack = bg_stack.child(kui_ui::div(ui).absolute().inset_0().opacity(alpha).child(scene_canvas(ui, cur, card_w, card_h)));

    kui_ui::div(ui)
        .relative().w(card_w).max_w(554.0).h(card_h)
        .rounded(r).overflow_hidden()
        .child(bg_stack)
        .child(
            kui_ui::div(ui)
                .absolute().inset_0().p(16.0)
                .flex_col().justify_between().items_start()
                .child(
                    kui_ui::div(ui)
                        .rounded(r).bg(kgpui::black().opacity(0.34))
                        .px_pad(10.0).py_pad(7.0)
                        .child(kui_ui::text_el(ui, titles[cur]).text_size(14.0).font_medium().text_color(kgpui::white()).whitespace_nowrap())
                )
                .child(control_el)
        )
}
