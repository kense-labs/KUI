// CoverFlow — 3D pinhole-projected alpine hiking trail rail with velocity throws,
// edge resistance, reflections, caption transitions, animated ticks, and hike stats.
// Source-to-source pure-K port of KUI `components/cover_flow.rs` and `extra_story/cover_flow.rs`.

namespace kui_cover_flow;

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
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

let TRAIL_COUNT: i64 = 7;
let ASPECT: f32 = 0.8;
let CARD_FADE_EDGE: f32 = 2.7;

struct CoverFlowItem {
    id: const u8[:] = "",
    title: const u8[:] = "",
    subtitle: const u8[:] = "",
    meta_a: const u8[:] = "",
    meta_b: const u8[:] = "",
    meta_c: const u8[:] = "",
    scene_idx: i64 = 0,
}

struct State {
    id_str: const u8[:] = "kui-cover-flow",
    label: const u8[:] = "Hiking photos",
    active: i64 = 2,
    use_custom_items: bool = false,
    story_card_sizing: bool = true,
    show_footer: bool = true,
    items: CoverFlowItem[>..] = [],
}

fn new(id: const u8[:] = "kui-cover-flow") -> State {
    State {
        id_str: id,
        label: "Hiking photos",
        active: 2,
        use_custom_items: false,
        story_card_sizing: true,
        show_footer: true,
        items: [],
    }
}

// Exact port of Rust offset / resisted / landing
fn offset_idx(index: i64, direction: f32, last: i64) -> i64 {
    if direction < 0.0 {
        return max(0, index - 1);
    }
    min(last, index + 1)
}

fn resisted(position: f32, last: i64) -> f32 {
    let edge = kui_ui::clampf(position, 0.0, last);
    let beyond = position - edge;
    edge + beyond / (1.0 + 4.0 * abs(beyond))
}

fn landing(position: f32, velocity: f32, origin: i64, last: i64) -> i64 {
    let predicted = kui_ui::clampf(round(position + velocity * 0.24), 0.0, last) as i64;
    if predicted == origin && abs(velocity) >= 1.2 {
        return offset_idx(origin, velocity, last);
    }
    predicted
}

fn trail_name(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx == 0 { return kui::tr(ui, "Sunrise Lake", "日出湖"); }
    if idx == 1 { return kui::tr(ui, "Mount Storm King", "风暴王山"); }
    if idx == 2 { return kui::tr(ui, "Wonder Lake", "奇迹湖"); }
    if idx == 3 { return kui::tr(ui, "Wonderland Trail", "仙境步道"); }
    if idx == 4 { return kui::tr(ui, "Manzanita Lake", "曼萨尼塔湖"); }
    if idx == 5 { return kui::tr(ui, "Denali Overlook", "德纳里观景台"); }
    kui::tr(ui, "Paradise Meadows", "天堂草甸")
}

fn trail_location(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx == 0 { return kui::tr(ui, "Mount Rainier, Washington", "华盛顿州雷尼尔山"); }
    if idx == 1 { return kui::tr(ui, "Olympic Peninsula, Washington", "华盛顿州奥林匹克半岛"); }
    if idx == 2 { return kui::tr(ui, "Denali, Alaska", "阿拉斯加州德纳里"); }
    if idx == 3 { return kui::tr(ui, "Mount Rainier, Washington", "华盛顿州雷尼尔山"); }
    if idx == 4 { return kui::tr(ui, "Lassen Volcanic, California", "加利福尼亚州拉森火山"); }
    if idx == 5 { return kui::tr(ui, "Denali, Alaska", "阿拉斯加州德纳里"); }
    kui::tr(ui, "Mount Rainier, Washington", "华盛顿州雷尼尔山")
}

fn trail_distance(idx: i64) -> const u8[:] {
    if idx == 0 { return "3.2 mi"; }
    if idx == 1 { return "4.0 mi"; }
    if idx == 2 { return "2.6 mi"; }
    if idx == 3 { return "6.8 mi"; }
    if idx == 4 { return "1.8 mi"; }
    if idx == 5 { return "2.9 mi"; }
    "5.2 mi"
}

fn trail_ascent(idx: i64) -> const u8[:] {
    if idx == 0 { return "480 ft"; }
    if idx == 1 { return "2,060 ft"; }
    if idx == 2 { return "160 ft"; }
    if idx == 3 { return "1,520 ft"; }
    if idx == 4 { return "70 ft"; }
    if idx == 5 { return "420 ft"; }
    "1,400 ft"
}

fn trail_light(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx == 0 { return kui::tr(ui, "Morning", "清晨"); }
    if idx == 1 { return kui::tr(ui, "Late afternoon", "傍晚"); }
    if idx == 2 { return kui::tr(ui, "Sunset", "日落"); }
    if idx == 3 { return kui::tr(ui, "Morning", "清晨"); }
    if idx == 4 { return kui::tr(ui, "Midday", "正午"); }
    if idx == 5 { return kui::tr(ui, "Blue hour", "暮色"); }
    kui::tr(ui, "Sunrise", "日出")
}

fn item_count(st: const State&) -> i64 {
    if st.use_custom_items { return st.items.len; }
    TRAIL_COUNT
}

fn item_title(st: const State&, ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if st.use_custom_items && idx >= 0 && idx < st.items.len {
        return st.items[idx].title;
    }
    trail_name(ui, idx)
}

fn item_subtitle(st: const State&, ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if st.use_custom_items && idx >= 0 && idx < st.items.len {
        return st.items[idx].subtitle;
    }
    trail_location(ui, idx)
}

fn item_scene(st: const State&, idx: i64) -> i64 {
    if st.use_custom_items && idx >= 0 && idx < st.items.len {
        return st.items[idx].scene_idx;
    }
    idx
}

fn bit_for(idx: i64) -> i64 {
    if idx < 0 || idx >= 60 { return 0; }
    1 << idx
}

fn project_col(cx: f32, width: f32, dist: f32, u: f32, reduce: bool) -> f32, f32 {
    let d = abs(dist);
    let first = kui_ui::clampf(d, 0.0, 1.0);
    let second = kui_ui::clampf(d - 1.0, 0.0, 1.0);
    let rest: f32 = if d > 2.0 { d - 2.0 } else { 0.0 };
    let sign: f32 = if dist < 0.0 { -1.0 } else if dist > 0.0 { 1.0 } else { 0.0 };
    let pi: f32 = 3.14159265;
    let angle = if reduce { 0.0 } else { kui_ui::clampf(dist, -1.0, 1.0) * (pi * 0.25) };
    let sa = sin(angle);
    let ca = cos(angle);
    let offset = sign * width * (0.8015 * first + 0.3687 * second + 0.129 * rest);
    let depth = width * (0.3807 * first + 0.1403 * second + 0.0675 * rest);
    let plane = (u - 0.5) * width;
    let camera = width * 3.4;
    let scale = camera / (camera + depth - plane * sa);
    return cx + (offset + plane * ca) * scale, scale;
}

// Exact port of Rust Projection::hit
fn projection_hit(cx: f32, bottom: f32, card_w: f32, card_h: f32, dist: f32, reduce: bool, px_x: f32, px_y: f32) -> bool {
    let left, near = project_col(cx, card_w, dist, 0.0, reduce);
    let right, far = project_col(cx, card_w, dist, 1.0, reduce);
    if right <= left + 0.001 { return false; }
    let t = kui_ui::clamp01((px_x - left) / (right - left));
    let top = bottom - card_h * (near + (far - near) * t);
    px_x >= left && px_x <= right && px_y >= top && px_y <= bottom
}

fn fill_proj_quad(
    dl: kui_ui::DrawList&,
    pb: kui_ui::PathBuilder&,
    cx: f32,
    bottom: f32,
    card_w: f32,
    card_h: f32,
    dist: f32,
    reduce: bool,
    u0: f32,
    v0: f32,
    u1: f32,
    v1: f32,
    col: kgpui::Hsla,
) {
    let x0, s0 = project_col(cx, card_w, dist, u0, reduce);
    let x1, s1 = project_col(cx, card_w, dist, u1, reduce);
    let top0 = bottom - card_h * s0;
    let top1 = bottom - card_h * s1;
    let y00 = top0 + (bottom - top0) * v0;
    let y01 = top0 + (bottom - top0) * v1;
    let y10 = top1 + (bottom - top1) * v0;
    let y11 = top1 + (bottom - top1) * v1;
    pb.reset();
    pb.move_to(kgpui::Point { x: x0, y: y00 });
    pb.line_to(kgpui::Point { x: x1, y: y10 });
    pb.line_to(kgpui::Point { x: x1, y: y11 });
    pb.line_to(kgpui::Point { x: x0, y: y01 });
    pb.close();
    pb.fill_into(dl, col);
}

fn fill_proj_tri(
    dl: kui_ui::DrawList&,
    pb: kui_ui::PathBuilder&,
    cx: f32,
    bottom: f32,
    card_w: f32,
    card_h: f32,
    dist: f32,
    reduce: bool,
    ua: f32,
    va: f32,
    ub: f32,
    vb: f32,
    uc: f32,
    vc: f32,
    col: kgpui::Hsla,
) {
    let xa, sa = project_col(cx, card_w, dist, ua, reduce);
    let xb, sb = project_col(cx, card_w, dist, ub, reduce);
    let xc, sc = project_col(cx, card_w, dist, uc, reduce);
    let ya = bottom - card_h * sa * (1.0 - va);
    let yb = bottom - card_h * sb * (1.0 - vb);
    let yc = bottom - card_h * sc * (1.0 - vc);
    pb.reset();
    pb.move_to(kgpui::Point { x: xa, y: ya });
    pb.line_to(kgpui::Point { x: xb, y: yb });
    pb.line_to(kgpui::Point { x: xc, y: yc });
    pb.close();
    pb.fill_into(dl, col);
}

fn paint_trail_card(
    dl: kui_ui::DrawList&,
    pb: kui_ui::PathBuilder&,
    idx: i64,
    cx: f32,
    bottom: f32,
    card_w: f32,
    card_h: f32,
    dist: f32,
    reduce: bool,
    alpha: f32,
) {
    let k = idx % 7;
    var sky_a = kui_ui::rgb(0x4f78a8);
    var sky_b = kui_ui::rgb(0xf2cfa4);
    var mtn_a = kui_ui::rgb(0x4e5f70);
    var mtn_b = kui_ui::rgb(0x2b4536);
    var ground = kui_ui::rgb(0x36607d);
    var accent = kui_ui::rgb(0xfaf0e2);

    if k == 1 {
        sky_a = kui_ui::rgb(0x365b86);
        sky_b = kui_ui::rgb(0xc69e74);
        mtn_a = kui_ui::rgb(0x2d4347);
        mtn_b = kui_ui::rgb(0x1f3529);
        ground = kui_ui::rgb(0x204d66);
        accent = kui_ui::rgb(0xe8c494);
    } else if k == 2 {
        sky_a = kui_ui::rgb(0x454672);
        sky_b = kui_ui::rgb(0xe8997c);
        mtn_a = kui_ui::rgb(0x70566b);
        mtn_b = kui_ui::rgb(0x3a323e);
        ground = kui_ui::rgb(0x484f6e);
        accent = kui_ui::rgb(0xfcd2ba);
    } else if k == 3 {
        sky_a = kui_ui::rgb(0x7a8fa3);
        sky_b = kui_ui::rgb(0xdbe2e8);
        mtn_a = kui_ui::rgb(0x52616c);
        mtn_b = kui_ui::rgb(0x2f4938);
        ground = kui_ui::rgb(0x4f685a);
        accent = kui_ui::rgb(0x7e4d32);
    } else if k == 4 {
        sky_a = kui_ui::rgb(0x2867a8);
        sky_b = kui_ui::rgb(0x98c6ea);
        mtn_a = kui_ui::rgb(0x637382);
        mtn_b = kui_ui::rgb(0x264b35);
        ground = kui_ui::rgb(0x275b86);
        accent = kui_ui::rgb(0xf7fafd);
    } else if k == 5 {
        sky_a = kui_ui::rgb(0x1c2848);
        sky_b = kui_ui::rgb(0x5e6e9c);
        mtn_a = kui_ui::rgb(0x344263);
        mtn_b = kui_ui::rgb(0x212a40);
        ground = kui_ui::rgb(0x1a2034);
        accent = kui_ui::rgb(0xc6d4f0);
    } else if k == 6 {
        sky_a = kui_ui::rgb(0x5b76a8);
        sky_b = kui_ui::rgb(0xf4c49c);
        mtn_a = kui_ui::rgb(0x6a6e82);
        mtn_b = kui_ui::rgb(0x43683b);
        ground = kui_ui::rgb(0x5e7d44);
        accent = kui_ui::rgb(0xfdf2e4);
    }

    let x_l, s_l = project_col(cx, card_w, dist, 0.0, reduce);
    let x_r, s_r = project_col(cx, card_w, dist, 1.0, reduce);
    let proj_w = x_r - x_l;

    // Grounded soft drop shadow (offset (0, 4), black 0.29)
    pb.reset();
    pb.add_rounded_rect(x_l + proj_w * 0.05, bottom - 4.0, proj_w * 0.90, 9.0, 4.5, 4.5);
    pb.fill_into(dl, kgpui::black().opacity(0.29 * alpha));

    // Parallax drift (0.055)
    let drift = if reduce { 0.0 } else { kui_ui::clampf(dist, -1.0, 1.0) * 0.055 };

    fill_proj_quad(dl, pb, cx, bottom, card_w, card_h, dist, reduce, 0.0, 0.0, 1.0, 0.34, sky_a.opacity(alpha));
    fill_proj_quad(dl, pb, cx, bottom, card_w, card_h, dist, reduce, 0.0, 0.32, 1.0, 0.58, sky_b.opacity(alpha));

    let peak_u = kui_ui::clampf((if (k % 2) == 0 { 0.56 } else { 0.42 }) + drift, 0.18, 0.82);
    fill_proj_tri(dl, pb, cx, bottom, card_w, card_h, dist, reduce, 0.0, 0.62, peak_u, 0.24, 1.0, 0.62, mtn_a.opacity(alpha));
    fill_proj_tri(dl, pb, cx, bottom, card_w, card_h, dist, reduce, max(0.0, peak_u - 0.16), 0.39, peak_u, 0.24, min(1.0, peak_u + 0.16), 0.39, accent.opacity(0.86 * alpha));

    fill_proj_tri(dl, pb, cx, bottom, card_w, card_h, dist, reduce, 0.0, 0.72, kui_ui::clampf(0.24 + drift * 0.7, 0.05, 0.55), 0.48, 0.62, 0.72, mtn_b.opacity(alpha));
    fill_proj_tri(dl, pb, cx, bottom, card_w, card_h, dist, reduce, 0.44, 0.72, kui_ui::clampf(0.80 + drift * 0.7, 0.45, 0.95), 0.50, 1.0, 0.72, mtn_b.opacity(alpha));

    fill_proj_quad(dl, pb, cx, bottom, card_w, card_h, dist, reduce, 0.0, 0.64, 1.0, 1.0, ground.opacity(alpha));
    fill_proj_quad(dl, pb, cx, bottom, card_w, card_h, dist, reduce, 0.24, 0.72, 0.76, 0.78, sky_b.opacity(0.45 * alpha));
    fill_proj_quad(dl, pb, cx, bottom, card_w, card_h, dist, reduce, 0.34, 0.83, 0.66, 0.87, accent.opacity(0.32 * alpha));

    // Multi-band vertically fading reflection (0.15 * h, alpha 0.18 fading to 0 over 0.88)
    let refl_h0 = card_h * s_l * 0.15;
    let refl_h1 = card_h * s_r * 0.15;
    var band: i64 = 0;
    while band < 5 {
        let f0 = (band as f32) / 5.0;
        let f1 = ((band + 1) as f32) / 5.0;
        let fm = (f0 + f1) * 0.5;
        let fade = max(0.0, 1.0 - min(1.0, fm / 0.88)) * 0.18 * alpha;
        if fade > 0.002 {
            pb.reset();
            pb.move_to(kgpui::Point { x: x_l, y: bottom + 1.0 + refl_h0 * f0 });
            pb.line_to(kgpui::Point { x: x_r, y: bottom + 1.0 + refl_h1 * f0 });
            pb.line_to(kgpui::Point { x: x_r, y: bottom + 1.0 + refl_h1 * f1 });
            pb.line_to(kgpui::Point { x: x_l, y: bottom + 1.0 + refl_h0 * f1 });
            pb.close();
            pb.fill_into(dl, ground.opacity(fade));
        }
        band += 1;
    }

    let veil_a = kui_ui::clampf(abs(dist) * 0.17, 0.0, 0.47) * alpha;
    if veil_a > 0.005 {
        fill_proj_quad(dl, pb, cx, bottom, card_w, card_h, dist, reduce, 0.0, 0.0, 1.0, 1.0, kgpui::black().opacity(veil_a));
    }
}

fn stat_cell(ui: kui_ui::Ui&, label: const u8[:], value: const u8[:], compact: bool, p: kui::Paint) -> kui_ui::El {
    kui_ui::div(ui)
        .flex()
        .flex_col()
        .gap(2.0)
        .child(kui_ui::div(ui).text_size(12.0).text_color(p.secondary).whitespace_nowrap().child(kui_ui::text_el(ui, label)))
        .child(
            kui_ui::div(ui)
                .text_size(if compact { 15.0 } else { 17.0 })
                .line_height(22.0)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap()
                .child(kui_ui::text_el(ui, value)),
        )
}

fn mouse_down_pos_in(ui: const kui_ui::Ui&, b: kui_ui::Bounds) -> f32, f32, bool {
    var i: i64 = 0;
    while i < ui.events.len {
        let ev = ui.events[i];
        if ev.kind == kui_ui::UiEventKind.MouseDown && b.contains(kui_ui::point(ev.x, ev.y)) {
            return ev.x, ev.y, true;
        }
        i += 1;
    }
    return 0.0, 0.0, false;
}

fn wheel_horiz_delta(ui: const kui_ui::Ui&) -> f32, bool {
    var total: f32 = 0.0;
    var has_ev = false;
    var i: i64 = 0;
    while i < ui.events.len {
        let ev = ui.events[i];
        if ev.kind == kui_ui::UiEventKind.MouseWheel && !ev.ctrl && !ev.meta {
            if abs(ev.dx) > abs(ev.dy) && abs(ev.dx) > 0.1 {
                total += ev.dx;
                has_ev = true;
            }
        }
        i += 1;
    }
    return total, has_ev;
}

fn render(st: State&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let count = item_count(st);

    let container_w = min(521.61, max(240.0, ui.viewport_w - 32.0));
    if count == 0 {
        return kui_ui::div(ui)
            .w_full().p(20.0).bg(p.stage).text_color(p.secondary)
            .flex().items_center().justify_center().min_h(160.0)
            .child(kui_ui::text_el(ui, kui::tr(ui, "No photos", "暂无照片")).text_size(14.0));
    }

    let last = count - 1;
    let sid = kui_ui::eid_hash(st.id_str);
    let stage_eid = kui_ui::eid_child(sid, "stage");
    let save_eid = kui_ui::eid_child(sid, "save");
    let drag_sid = kui_ui::eid_child(sid, "drag");
    let vel_sid = kui_ui::eid_child(sid, "vel");
    let cap_sid = kui_ui::eid_child(sid, "cap");
    let tick_base = kui_ui::eid_child(sid, "tick");

    let compact = ui.viewport_w <= 440.0;
    let open_t = kui_ui::clamp01((container_w - 342.0) / 179.61);
    let card_w = if st.story_card_sizing {
        min(container_w * 0.62, 184.68 + (172.0 - 184.68) * open_t)
    } else {
        kui_ui::clampf(container_w * 0.38, 168.0, 272.0)
    };
    let card_h = card_w / ASPECT;
    let stage_h = card_h * (1.0 + 0.10 * open_t) + 30.1;
    let drag_step = max(1.0, card_w * 0.66);
    let cx = container_w * 0.5;
    let baseline = 8.0 + card_h;

    var clicked_tick: i64 = -1;
    var ti: i64 = 0;
    while ti < count {
        if ui.was_clicked(kui_ui::eid_index(tick_base, ti)) { clicked_tick = ti; }
        ti += 1;
    }
    let clicked_save = ui.was_clicked(save_eid);
    let stage_hovered = ui.is_hovered(stage_eid);
    let stage_clicked = ui.was_clicked(stage_eid);
    let sb = ui.bounds_of(stage_eid);

    var active: i64 = max(0, min(st.active, last));
    var saved_mask: i64 = 0;
    var rail_pos: f32 = active;
    var dragging = false;
    var cap_from: i64 = active;
    var cap_dir: f32 = 1.0;
    var cap_t: f32 = 1.0;
    var needs_raf = false;

    // Initialize retained state
    {
        let r .= ui.state_of(sid);
        if !r.initialized {
            r.initialized = true;
            r.int_val = active;
            r.float_val = 0.0;
            r.primary_slide = kui_ui::slide_new(active);
        }
        active = r.int_val;
    }
    {
        let cs .= ui.state_of(cap_sid);
        if !cs.initialized {
            cs.initialized = true;
            cs.int_val = active;
            cs.float_val = 1.0;
            cs.primary_slide = kui_ui::slide_new(1.0);
        }
    }

    // Read current rail_pos before hit test / drag
    {
        let r .= ui.state_of(sid);
        let rv, _ = r.primary_slide.value(rm);
        rail_pos = rv;
    }

    // Drag & velocity tracking
    var drag_released = false;
    var was_click_only = false;
    var release_vel: f32 = 0.0;
    var drag_origin_idx: i64 = active;
    var drag_dx_px: f32 = 0.0;
    var dr_active = false;
    var dr_start_x: f32 = 0.0;
    var dr_orig_pos: f32 = rail_pos;
    var vl_last_x: f32 = 0.0;
    var vl_speed: f32 = 0.0;
    var vl_last_t: f64 = 0.0;

    {
        let dr .= ui.state_of(drag_sid);
        dr_active = dr.bool_val;
        drag_origin_idx = dr.int_val;
        dr_start_x = dr.float_val;
        dr_orig_pos = dr.float_val2;
    }
    {
        let vl .= ui.state_of(vel_sid);
        vl_last_x = vl.float_val;
        vl_speed = vl.float_val2;
        vl_last_t = vl.clock.start_secs;
    }
    let md_x, _, md_hit = mouse_down_pos_in(ui, sb);
    if !dr_active && md_hit {
        dr_active = true;
        drag_origin_idx = active;
        dr_start_x = md_x;
        dr_orig_pos = rail_pos;
        vl_last_x = md_x;
        vl_speed = 0.0;
        vl_last_t = kui_ui::now_secs();
        ui.set_focus(stage_eid, false);
    }
    if dr_active {
        dragging = true;
        var released = !ui.mouse_down_left;
        var live_set = false;
        var live_val: f32 = rail_pos;
        var ei: i64 = 0;
        while ei < ui.events.len {
            let uev = ui.events[ei];
            if uev.kind == kui_ui::UiEventKind.MouseMove {
                let now_t = kui_ui::now_secs();
                let dt = (now_t - vl_last_t) as f32;
                if dt > 0.004 {
                    let raw_v = -((uev.x - vl_last_x) / drag_step) / dt;
                    vl_speed = kui_ui::clampf(raw_v, -18.0, 18.0);
                    vl_last_x = uev.x;
                    vl_last_t = now_t;
                }
                if !rm {
                    let delta_cards = (dr_start_x - uev.x) / drag_step;
                    live_val = resisted(dr_orig_pos + delta_cards, last);
                    live_set = true;
                    rail_pos = live_val;
                }
            } else if uev.kind == kui_ui::UiEventKind.MouseUp {
                released = true;
            }
            ei += 1;
        }
        if live_set {
            let r .= ui.state_of(sid);
            r.primary_slide.reset(live_val);
        }
        drag_dx_px = ui.mouse_pos.x - dr_start_x;
        if released {
            dr_active = false;
            dragging = false;
            let fresh = (kui_ui::now_secs() - vl_last_t) < 0.105;
            release_vel = if fresh { vl_speed } else { 0.0 };
            if abs(drag_dx_px) >= 5.0 {
                drag_released = true;
            } else {
                was_click_only = true;
            }
        }
    }
    {
        let dr .= ui.state_of(drag_sid);
        dr.bool_val = dr_active;
        dr.int_val = drag_origin_idx;
        dr.float_val = dr_start_x;
        dr.float_val2 = dr_orig_pos;
    }
    {
        let vl .= ui.state_of(vel_sid);
        vl.float_val = vl_last_x;
        vl.float_val2 = vl_speed;
        vl.clock.start_secs = vl_last_t;
    }

    // Horizontal wheel scrolling
    let wheel_dx, has_wheel = wheel_horiz_delta(ui);
    var wheel_target: i64 = -1;
    if has_wheel && stage_hovered && !dragging {
        if rm {
            wheel_target = offset_idx(active, if wheel_dx > 0.0 { 1.0 } else { -1.0 }, last);
        } else {
            let next_pos = resisted(rail_pos + wheel_dx / drag_step, last);
            let r .= ui.state_of(sid);
            r.primary_slide.reset(next_pos);
            r.clock.restart(false);
            rail_pos = next_pos;
            wheel_target = kui_ui::clampf(round(next_pos), 0.0, last) as i64;
        }
    }

    // Build sorted visible card order (far -> near) for painter's order & reverse hit testing
    var vis_idx: i64[>..] = [];
    var ci_v: i64 = 0;
    while ci_v < count {
        if abs(ci_v - rail_pos) < CARD_FADE_EDGE {
            vis_idx.push(ci_v);
        }
        ci_v += 1;
    }
    // Insertion sort descending by |i - rail_pos|
    var si_s: i64 = 1;
    while si_s < vis_idx.len {
        let key_i = vis_idx[si_s];
        let key_d = abs(key_i - rail_pos);
        var j: i64 = si_s - 1;
        while j >= 0 && abs(vis_idx[j] - rail_pos) < key_d {
            vis_idx[j + 1] = vis_idx[j];
            j -= 1;
        }
        vis_idx[j + 1] = key_i;
        si_s += 1;
    }

    // Resolve target index
    var cap_changed = false;
    var cap_old_idx: i64 = active;
    var cap_new_dir: f32 = 1.0;
    {
        let r .= ui.state_of(sid);
        var target = r.int_val;
        var use_release = false;

        if clicked_tick >= 0 && clicked_tick < count {
            target = clicked_tick;
        } else if drag_released {
            if rm {
                if drag_dx_px <= -40.0 {
                    target = min(last, drag_origin_idx + 1);
                } else if drag_dx_px >= 40.0 {
                    target = max(0, drag_origin_idx - 1);
                } else {
                    target = drag_origin_idx;
                }
            } else {
                target = landing(rail_pos, release_vel, drag_origin_idx, last);
                use_release = true;
            }
        } else if (stage_clicked || was_click_only) && sb.size.width > 1.0 {
            let local_x = ui.mouse_pos.x - sb.origin.x;
            let local_y = ui.mouse_pos.y - sb.origin.y;
            // Hit test topmost (nearest) visible card first
            var hi: i64 = vis_idx.len - 1;
            while hi >= 0 {
                let card_i = vis_idx[hi];
                let d_hit = card_i - rail_pos;
                if projection_hit(cx, baseline, card_w, card_h, d_hit, rm, local_x, local_y) {
                    target = card_i;
                    break;
                }
                hi -= 1;
            }
        } else if wheel_target >= 0 {
            target = wheel_target;
        } else if ui.is_focused(stage_eid) {
            if ui.key_pressed_named("Left") { target = max(0, r.int_val - 1); }
            else if ui.key_pressed_named("Right") { target = min(last, r.int_val + 1); }
            else if ui.key_pressed_named("Home") { target = 0; }
            else if ui.key_pressed_named("End") { target = last; }
        }

        // Wheel settle timer (110ms)
        if !dragging && !rm && r.clock.start_secs >= 0.0 {
            let age_w = r.clock.age(false);
            if age_w >= 0.11 {
                r.clock.stop();
                r.primary_slide.duration(target, 0.42, false);
            } else {
                needs_raf = true;
            }
        }

        if target != r.int_val {
            cap_changed = true;
            cap_old_idx = r.int_val;
            cap_new_dir = if target > r.int_val { 1.0 } else { -1.0 };

            r.int_val = target;
            if !has_wheel || rm {
                if use_release {
                    var eff_v = release_vel;
                    if (target == 0 && eff_v < 0.0) || (target == last && eff_v > 0.0) {
                        eff_v = 0.0;
                    }
                    r.primary_slide.release(target, eff_v, 0.42, rm);
                } else {
                    r.primary_slide.duration(target, 0.42, rm);
                }
            }
        } else if use_release {
            var eff_v = release_vel;
            if (target == 0 && eff_v < 0.0) || (target == last && eff_v > 0.0) {
                eff_v = 0.0;
            }
            r.primary_slide.release(target, eff_v, 0.42, rm);
        }

        if clicked_save {
            let bit = bit_for(r.int_val);
            let m = r.float_val as i64;
            if (m & bit) != 0 { r.float_val = m - bit; }
            else { r.float_val = m + bit; }
        }

        if !dragging && !has_wheel {
            let rv, ra = r.primary_slide.value(rm);
            rail_pos = rv;
            if ra { needs_raf = true; }
        }

        active = r.int_val;
        saved_mask = r.float_val as i64;
    }

    {
        let cs .= ui.state_of(cap_sid);
        if cap_changed {
            cs.int_val = cap_old_idx;
            cs.float_val = cap_new_dir;
            cs.primary_slide.reset(0.0);
            cs.primary_slide.duration(1.0, 0.16, rm);
        }
        cap_from = cs.int_val;
        cap_dir = cs.float_val;
        let ct, ca = cs.primary_slide.value(rm);
        cap_t = kui_ui::clamp01(ct);
        if ca { needs_raf = true; }
    }

    if needs_raf {
        ui.request_animation_frame();
    }

    st.active = active;

    // Recompute painter order with updated rail_pos
    vis_idx.resize(0, 0);
    ci_v = 0;
    while ci_v < count {
        if abs(ci_v - rail_pos) < CARD_FADE_EDGE {
            vis_idx.push(ci_v);
        }
        ci_v += 1;
    }
    si_s = 1;
    while si_s < vis_idx.len {
        let key_i = vis_idx[si_s];
        let key_d = abs(key_i - rail_pos);
        var j: i64 = si_s - 1;
        while j >= 0 && abs(vis_idx[j] - rail_pos) < key_d {
            vis_idx[j + 1] = vis_idx[j];
            j -= 1;
        }
        vis_idx[j + 1] = key_i;
        si_s += 1;
    }

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    var vi: i64 = 0;
    while vi < vis_idx.len {
        let ci = vis_idx[vi];
        let dist = ci - rail_pos;
        let ad = abs(dist);
        let alpha = kui_ui::clamp01((CARD_FADE_EDGE - ad) / (CARD_FADE_EDGE - 2.0));
        paint_trail_card(dl, pb, item_scene(st, ci), cx, baseline, card_w, card_h, dist, rm, alpha);
        vi += 1;
    }

    var stage = kui_ui::div(ui)
        .id_u64(stage_eid)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, st.label, "徒步风景"))
        .tab_index(0)
        .focus_ring(p.focus)
        .w(container_w)
        .h(stage_h)
        .overflow_hidden()
        .child(kui_ui::canvas_el(ui, container_w, stage_h, dl.vertices));
    if dragging {
        stage = stage.cursor(kgpui::CursorStyle.ClosedHand);
    } else {
        stage = stage.cursor_grab();
    }

    // Animated caption (±6px slide + crossfade over 0.16s)
    var caption_box = kui_ui::div(ui)
        .relative()
        .w(container_w)
        .min_h(48.0)
        .px_pad(16.0)
        .overflow_hidden()
        .flex()
        .flex_col()
        .items_center()
        .justify_center();

    if cap_t < 0.999 && cap_from != active && !rm {
        caption_box = caption_box.child(
            kui_ui::div(ui)
                .absolute().top(-6.0 * cap_dir * cap_t).left(16.0).right(16.0)
                .flex().flex_col().items_center().gap(2.0)
                .opacity(1.0 - cap_t)
                .child(kui_ui::div(ui).text_size(18.0).line_height(24.0).font_medium().text_color(p.ink).child(kui_ui::text_el(ui, item_title(st, ui, cap_from))))
                .child(kui_ui::div(ui).text_size(14.0).line_height(20.0).text_color(p.secondary).child(kui_ui::text_el(ui, item_subtitle(st, ui, cap_from)))),
        );
    }
    let cur_cap_y: f32 = if rm { 0.0 } else { 6.0 * cap_dir * (1.0 - cap_t) };
    caption_box = caption_box.child(
        kui_ui::div(ui)
            .relative().top(cur_cap_y)
            .flex().flex_col().items_center().gap(2.0)
            .opacity(if rm { 1.0 } else { cap_t })
            .child(kui_ui::div(ui).text_size(18.0).line_height(24.0).font_medium().text_color(p.ink).child(kui_ui::text_el(ui, item_title(st, ui, active))))
            .child(kui_ui::div(ui).text_size(14.0).line_height(20.0).text_color(p.secondary).child(kui_ui::text_el(ui, item_subtitle(st, ui, active)))),
    );

    // Animated ticks (16x24, flex_wrap, no gap, smooth pill width & color)
    var ticks = kui_ui::div(ui).w(container_w).flex().flex_wrap().items_center().justify_center();
    var tki: i64 = 0;
    while tki < count {
        let sel = tki == active;
        let tkeid = kui_ui::eid_index(tick_base, tki);
        let active_w = if rm {
            if sel { 1.0 } else { 0.0 }
        } else {
            kui_ui::clamp01(1.0 - abs(tki - rail_pos))
        };
        let pill_w = 5.0 + active_w * 7.0;
        let pill_col = p.faint.opacity(0.48).blend(p.ink.opacity(active_w));
        var tick_aria: u8[>..] = [];
        format(tick_aria, kui::tr(ui, "Show ", "显示 "), item_title(st, ui, tki));
        ticks = ticks.child(
            kui_ui::div(ui)
                .id_u64(tkeid)
                .role(kgpui::Role.Button)
                .aria_label(tick_aria)
                .aria_toggled(if sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(-1)
                .w(16.0)
                .h(24.0)
                .flex()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .child(
                    kui_ui::div(ui)
                        .w(pill_w)
                        .h(5.0)
                        .rounded_full()
                        .bg(pill_col),
                ),
        );
        tki += 1;
    }

    var col_wrap = kui_ui::div(ui)
        .w(container_w)
        .flex()
        .flex_col()
        .gap(16.0)
        .child(stage)
        .child(caption_box)
        .child(ticks);

    if st.show_footer {
        let is_saved = (saved_mask & bit_for(active)) != 0;
        let save_lbl = if is_saved { kui::tr(ui, "Saved", "已收藏") } else { kui::tr(ui, "Save hike", "收藏路线") };

        let stats_row = kui_ui::div(ui)
            .flex()
            .flex_wrap()
            .items_center()
            .gap(if compact { 14.0 } else { 22.0 })
            .child(stat_cell(ui, kui::tr(ui, "Round trip", "往返"), trail_distance(active), compact, p))
            .child(stat_cell(ui, kui::tr(ui, "Elevation gain", "爬升"), trail_ascent(active), compact, p))
            .child(stat_cell(ui, kui::tr(ui, "Best light", "最佳光线"), trail_light(ui, active), compact, p));

        var save_btn = kui_ui::div(ui)
            .id_u64(save_eid)
            .role(kgpui::Role.Button)
            .aria_label(save_lbl)
            .aria_toggled(if is_saved { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .tab_index(0)
            .focus_ring(p.focus)
            .h(36.0)
            .px_pad(14.0)
            .rounded(r_surf)
            .border_1()
            .border_color(p.line)
            .bg(if ui.is_hovered(save_eid) { p.hover } else { p.panel })
            .flex()
            .items_center()
            .justify_center()
            .gap(8.0)
            .cursor_pointer()
            .text_size(14.0)
            .font_medium()
            .text_color(p.ink)
            .whitespace_nowrap()
            .child(kui::glyph_icon(ui, if is_saved { kui::Glyph.Check } else { kui::Glyph.Pin }, 16.0, p.ink))
            .child(kui_ui::text_el(ui, save_lbl));
        if compact {
            save_btn = save_btn.w_full();
        } else {
            save_btn = save_btn.flex_none();
        }

        var footer = kui_ui::div(ui)
            .w(container_w)
            .flex()
            .gap(12.0)
            .child(stats_row)
            .child(save_btn);
        if compact {
            footer = footer.flex_col().items_stretch();
        } else {
            footer = footer.items_center().justify_between();
        }
        col_wrap = col_wrap.child(footer);
    }

    kui_ui::div(ui)
        .w_full()
        .px_pad(16.0).py_pad(20.0)
        .bg(p.stage)
        .text_color(p.ink)
        .flex()
        .flex_col()
        .items_center()
        .justify_center()
        .child(col_wrap)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    var st = new("kui-cover-flow-demo");
    render(st, ui)
}
