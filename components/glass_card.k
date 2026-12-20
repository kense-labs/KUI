// GlassCard — A 4:5 photo card with a pointer-lit frosted glass panel and measured detail disclosure.
// Source-to-source pure-K port of KUI registry/src/components/glass_card.rs,
// apps/story/src/extra_story/glass_card.rs, and apps/story/assets/glass/profile.svg.

namespace kui_glass_card;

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

let INSET: f32 = 12.0;
let EXPAND_SECONDS: f32 = 0.42;

struct GlassCardOpenChanged {
    open: bool = false,
}

struct State {
    id_str: const u8[:] = "profile-card",
    title: const u8[:] = "Leon Zhu",
    subtitle: const u8[:] = "",
    aside_star: const u8[:] = "★",
    aside_text: const u8[:] = "4.9",
    image_alt: const u8[:] = "Portrait artwork",
    width: f32 = 360.0,
    solid: bool = false,
    controlled: bool = false,
    open: bool = false,
    following: bool = false,
    booked: bool = false,
    action_count: i64 = 0,
    tilt_deg: f32 = 6.0,
    progress: kui_ui::Slide = kui_ui::Slide {},
    fade: kui_ui::Slide = kui_ui::Slide {},
    ptr_x: kui_ui::Slide = kui_ui::Slide {},
    ptr_y: kui_ui::Slide = kui_ui::Slide {},
    highlight: kui_ui::Slide = kui_ui::Slide {},
    open_requests: bool[..16] = [],
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn new(id: const u8[:] = "profile-card") -> State {
    State {
        id_str: id,
        title: "Leon Zhu",
        subtitle: "Design lead, Lisbon",
        aside_star: "★",
        aside_text: "4.9",
        image_alt: "Leon Zhu",
        width: 360.0,
        solid: false,
        controlled: false,
        open: false,
        following: false,
        booked: false,
        action_count: 0,
        tilt_deg: 6.0,
        progress: kui_ui::slide_new(0.0),
        fade: kui_ui::slide_new(0.0),
        ptr_x: kui_ui::slide_snappy(0.0),
        ptr_y: kui_ui::slide_snappy(0.0),
        highlight: kui_ui::slide_snappy(0.0),
    }
}

fn is_open(st: const State&) -> bool { st.open }

fn set_open(st: State&, next: bool, rm: bool) {
    if st.open == next { return; }
    st.open = next;
    st.progress.duration(if next { 1.0 } else { 0.0 }, EXPAND_SECONDS, rm);
    st.fade.duration(if next { 1.0 } else { 0.0 }, if next { 0.18 } else { 0.14 }, rm);
}

fn request_open(st: State&, next: bool, rm: bool, ui: kui_ui::Ui&) {
    if st.open_requests.len < 16 { st.open_requests.push(next); }
    if !st.controlled {
        set_open(st, next, rm);
    }
    ui.request_animation_frame();
}

fn render_rim_canvas(
    ui: kui_ui::Ui&,
    w_px: f32,
    h_px: f32,
    radius: f32,
    dark: bool,
    rim: f32,
    px_norm: f32,
    py_norm: f32,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let base_a: f32 = if dark { 0.16 } else { 0.44 };
    let edge_a = base_a + rim * 0.42;
    pb.add_rounded_rect(0.5, 0.5, max(1.0, w_px - 1.0), max(1.0, h_px - 1.0), radius, radius);
    pb.stroke_into(dl, 1.0, kgpui::white().opacity(edge_a), true);

    if rim > 0.02 {
        let angle = atan2(py_norm, px_norm);
        let hx = (0.5 + cos(angle) * 0.36) * w_px;
        let hy = if sin(angle) <= 0.0 { 1.0 } else { h_px - 1.0 };
        pb.reset();
        pb.move_to(kgpui::Point { x: max(radius, hx - w_px * 0.32), y: hy });
        pb.line_to(kgpui::Point { x: min(w_px - radius, hx + w_px * 0.32), y: hy });
        pb.stroke_into(dl, 1.5, kgpui::white().opacity(rim * 0.52), true);
    }
    kui_ui::canvas_el(ui, w_px, h_px, dl.vertices)
}

fn btn_act(ui: const kui_ui::Ui&, eid: u64) -> bool {
    ui.was_clicked(eid) || (ui.is_focused(eid) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")))
}

fn render_with_body(
    st: State&,
    ui: kui_ui::Ui&,
    body_el: kui_ui::El,
    has_body: bool,
    body_h: f32,
) -> kui_ui::El {
    let p = kui::paint_get();
    let rm = is_reduced(ui);
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let ink = kui_ui::rgb(if dark { 0xf2f2f2 } else { 0x0b0b0b });
    let secondary = kui_ui::rgb(if dark { 0xb5b5b5 } else { 0x585858 });
    let radius = kui::surface_radius();

    let base = kui_ui::eid_hash(st.id_str);
    let frame_eid = kui_ui::eid_child(base, "glass-frame");
    let photo_eid = kui_ui::eid_child(base, "glass-card-photo");
    let panel_eid = kui_ui::eid_child(base, "glass-card-panel");
    let header_eid = kui_ui::eid_child(base, "glass-card-header");
    let details_eid = kui_ui::eid_child(base, "glass-card-details");

    // Guard photo click against clicks inside the expanded panel!
    let panel_b = ui.bounds_of(panel_eid);
    let click_in_panel = panel_b.size.width > 0.0 && panel_b.contains(ui.mouse_pos);
    let header_act = btn_act(ui, header_eid);
    let photo_act = ui.was_clicked(photo_eid) && !click_in_panel;

    if header_act || photo_act {
        request_open(st, !st.open, rm, ui);
    }
    // Native K key name "Escape" (fixes dead lowercase "escape"!) + focus restore to header
    if st.open && ui.key_pressed_named("Escape") {
        request_open(st, false, rm, ui);
        ui.set_focus(header_eid, true);
    }

    // Pointer tracking over the 4:5 card bounds
    let b = ui.bounds_of(frame_eid);
    let inside = b.size.width > 1.0 && b.size.height > 1.0 && b.contains(ui.mouse_pos);
    if inside && !rm {
        let nx = kui_ui::clampf(2.0 * (ui.mouse_pos.x - (b.origin.x + b.size.width * 0.5)) / b.size.width, -1.0, 1.0);
        let ny = kui_ui::clampf(2.0 * (ui.mouse_pos.y - (b.origin.y + b.size.height * 0.5)) / b.size.height, -1.0, 1.0);
        st.ptr_x.set(nx, rm);
        st.ptr_y.set(ny, rm);
        st.highlight.set(1.0, rm);
    } else {
        st.ptr_x.set(0.0, rm);
        st.ptr_y.set(0.0, rm);
        st.highlight.set(0.0, rm);
    }

    let open_raw, open_act = st.progress.value(rm);
    let fade_raw, fade_act = st.fade.value(rm);
    let px_val, px_act = st.ptr_x.value(rm);
    let py_val, py_act = st.ptr_y.value(rm);
    let rim_val, rim_act = st.highlight.value(rm);
    if open_act || fade_act || px_act || py_act || rim_act { ui.request_animation_frame(); }

    let open_t = kui_ui::clamp01(open_raw);
    let fade_t = kui_ui::clamp01(fade_raw);
    let rim = if rm { 0.0 } else { kui_ui::clamp01(rim_val) };
    let px_n = if rm { 0.0 } else { px_val };
    let py_n = if rm { 0.0 } else { py_val };

    // Exact 4:5 aspect ratio (e.g. w(280) -> 280x350, w(360) -> 360x450), responsive to viewport
    let card_w = min(max(120.0, st.width), max(240.0, ui.viewport_w - 32.0));
    let card_h = card_w * 1.25;
    let inset = min(INSET, card_w / 5.0);
    let header_h: f32 = if st.subtitle.len > 0 { 73.0 } else { 51.0 };
    let measured_body = ui.bounds_of(details_eid).size.height;
    let body_full_h: f32 = if measured_body > 1.0 { measured_body } else { body_h };
    let max_body = max(0.0, card_h - inset * 2.0 - header_h);
    let panel_w = card_w - inset * 2.0;
    let panel_h = header_h + min(body_full_h, max_body) * open_t;

    // Photo zoom (1.001 + 0.049*open + 0.04*rim) + pointer parallax
    let zoom = if rm { 1.0 } else { 1.001 + 0.049 * open_t + 0.04 * rim };
    let pan_x = sin(radians(px_n * st.tilt_deg)) * 20.0;
    let pan_y = sin(radians(py_n * st.tilt_deg)) * 20.0;
    let zw = card_w * zoom;
    let zh_px = card_h * zoom;
    let zx = (card_w - zw) * 0.5;
    let zy = (card_h - zh_px) * 0.5;

    var photo_layer = kui_ui::div(ui)
        .id_u64(photo_eid)
        .aria_label(if st.image_alt.len > 0 { st.image_alt } else { st.title })
        .cursor_pointer()
        .absolute()
        .inset_0()
        .rounded(radius)
        .overflow_hidden()
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(zx).top(zy).w(zw).h(zh_px)
                .bg_gradient(kui_ui::rgb(0x91d7a4), kui_ui::rgb(0xd07ac5), 2.30)
                .child(
                    kui_ui::div(ui).absolute().left(-zw * 0.55 + pan_x).top(zh_px * 0.05 + pan_y)
                        .child(kui_ui::radial_glow_el(ui, zw * 1.35, zh_px * 0.90, kui_ui::rgb(0x76ed92).opacity(0.72)))
                )
                .child(
                    kui_ui::div(ui).absolute().left(zw * 0.25 + pan_x * 0.8).top(zh_px * 0.28 + pan_y * 0.8)
                        .child(kui_ui::radial_glow_el(ui, zw * 1.20, zh_px * 0.86, kui_ui::rgb(0xdf6ed2).opacity(0.68)))
                )
                .child(
                    kui_ui::div(ui).absolute().left(zw * 0.12 - pan_x * 0.5).top(-zh_px * 0.10 - pan_y * 0.5)
                        .child(kui_ui::radial_glow_el(ui, zw * 0.95, zh_px * 0.65, kui_ui::rgb(0x93ceb4).opacity(0.42)))
                )
        )
        .child(
            kui_ui::div(ui).absolute().left(0.0).right(0.0).bottom(0.0).h(card_h * 0.48)
                .bg_gradient(kgpui::transparent_black(), kgpui::black().opacity(0.14 + 0.10 * open_t), 1.5708)
        );
    if st.image_alt.len > 0 {
        photo_layer = photo_layer.role(kgpui::Role.Image);
    }

    var header_col = kui_ui::div(ui).flex_1().min_w_0().flex_col().gap(1.0)
        .child(kui_ui::text_el(ui, st.title).text_size(16.0).line_height(22.4).font_medium().text_color(ink).truncate());
    if st.subtitle.len > 0 {
        header_col = header_col.child(
            kui_ui::text_el(ui, st.subtitle).text_size(14.0).line_height(19.6).text_color(secondary).truncate()
        );
    }

    var header_el = kui_ui::div(ui)
        .id_u64(header_eid)
        .role(kgpui::Role.Button)
        .aria_label(st.title)
        .expanded(st.open)
        .tab_index(0)
        .w_full()
        .h(header_h)
        .flex_none()
        .px_pad(17.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(12.0)
        .cursor_pointer()
        .rounded(radius)
        .focus_ring(ink.opacity(0.85))
        .child(header_col);

    if st.aside_text.len > 0 {
        header_el = header_el.child(
            kui_ui::div(ui).flex_none().flex_row().items_center().gap(4.0)
                .when(st.aside_star.len > 0) {
                    it.child(kui_ui::text_el(ui, st.aside_star).text_size(14.0).font_medium().text_color(secondary))
                }
                .child(kui_ui::text_el(ui, st.aside_text).text_size(14.0).font_medium().whitespace_nowrap().text_color(ink))
        );
    }

    let tint_base = kui_ui::rgb(if dark { 0x191919 } else { 0xffffff });
    let panel_bg = tint_base.opacity(if st.solid { 1.0 } else { 0.62 });
    let panel_sh1 = kui_ui::box_shadow(kgpui::black().opacity(if dark { 0.36 } else { 0.14 }), kui_ui::point(0.0, 10.0), 26.0, -4.0);
    let panel_sh2 = kui_ui::box_shadow(kgpui::black().opacity(if dark { 0.22 } else { 0.08 }), kui_ui::point(0.0, 2.0), 8.0, 0.0);

    var panel = kui_ui::div(ui)
        .id_u64(panel_eid)
        .absolute()
        .bottom(inset)
        .left(inset)
        .right(inset)
        .h(panel_h)
        .overflow_hidden()
        .rounded(radius)
        .bg(panel_bg)
        .shadow(panel_sh1)
        .shadow(panel_sh2)
        .flex_col()
        .child(
            kui_ui::div(ui).absolute().inset_0()
                .child(render_rim_canvas(ui, panel_w, panel_h, radius, dark, rim, px_n, py_n))
        )
        .child(header_el);

    if has_body && (st.open || fade_t > 0.01) {
        panel = panel.child(
            kui_ui::div(ui)
                .id_u64(details_eid)
                .role(kgpui::Role.Region)
                .aria_label(st.title)
                .relative()
                .top(if rm { 0.0 } else { 6.0 * (1.0 - fade_t) })
                .w_full()
                .flex_1()
                .min_h(0.0)
                .overflow_y_scroll()
                .opacity(fade_t)
                .child(body_el)
        );
    }

    let outer_sh = kui_ui::box_shadow(kgpui::black().opacity(0.34), kui_ui::point(0.0, 22.0), 55.0, 0.0);
    kui_ui::div(ui)
        .id_u64(frame_eid)
        .relative()
        .w(card_w)
        .h(card_h)
        .rounded(radius)
        .bg(p.tray)
        .shadow(outer_sh)
        .overflow_hidden()
        .child(photo_layer)
        .child(panel)
}

fn render_profile_body(st: State&, ui: kui_ui::Ui&) -> kui_ui::El {
    let zh = is_zh(ui);
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let ink = kui_ui::rgb(if dark { 0xf2f2f2 } else { 0x0b0b0b });
    let secondary = kui_ui::rgb(if dark { 0xb5b5b5 } else { 0x585858 });
    let faint = kui_ui::rgb(if dark { 0x8c8c8c } else { 0x7d7d7d });
    let primary_bg = kui_ui::rgb(if dark { 0xbebebe } else { 0x373737 });
    let primary_text = kui_ui::rgb(if dark { 0x141414 } else { 0xffffff });
    let radius = kui::surface_radius();
    let base = kui_ui::eid_hash(st.id_str);
    let follow_eid = kui_ui::eid_child(base, "glass-follow");
    let book_eid = kui_ui::eid_child(base, "glass-book");

    if st.open && btn_act(ui, follow_eid) {
        st.following = !st.following;
        st.action_count += 1;
    }
    if st.open && btn_act(ui, book_eid) {
        st.booked = !st.booked;
        st.action_count += 1;
    }

    let bio = kui::tr(
        ui,
        "Leads design systems at Meridian. Mentors on motion, type, and shipping small teams fast.",
        "负责 Meridian 的设计系统。指导小团队打磨动效、字体和发布流程。",
    );
    let stat_labels: const u8[:][3] = [
        kui::tr(ui, "Sessions", "场次"),
        kui::tr(ui, "Followers", "关注者"),
        kui::tr(ui, "Replies in", "回复用时"),
    ];
    let stat_vals: const u8[:][3] = ["128", "12.4k", kui::tr(ui, "2 h", "2 小时")];
    var stats_row = kui_ui::div(ui).w_full().flex_row().gap(8.0);
    for si in 0..3 {
        stats_row = stats_row.child(
            kui_ui::div(ui).flex_1().min_w_0().flex_col().gap(2.0)
                .child(kui_ui::text_el(ui, stat_labels[si]).text_size(12.0).line_height(17.0).text_color(faint))
                .child(kui_ui::text_el(ui, stat_vals[si]).text_size(16.0).line_height(22.0).text_color(ink))
        );
    }

    let follow_lbl = if st.following { kui::tr(ui, "Following", "已关注") } else { kui::tr(ui, "Follow", "关注") };
    let book_lbl = if st.booked { kui::tr(ui, "Requested", "已申请") } else { kui::tr(ui, "Book a session", "预约会谈") };

    let actions_row = kui_ui::div(ui).w_full().flex_row().gap(8.0)
        .child(
            kui_ui::div(ui).id_u64(follow_eid).role(kgpui::Role.Button).aria_label(follow_lbl)
                .aria_toggled(if st.following { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(0).h(44.0).flex_1().min_w_0().px_pad(8.0).rounded(radius)
                .bg(primary_bg).hover_bg(primary_bg.blend(kgpui::white().opacity(0.12)))
                .focus_ring(ink.opacity(0.85))
                .flex_row().items_center().justify_center().cursor_pointer()
                .child(kui_ui::text_el(ui, follow_lbl).text_size(14.0).whitespace_nowrap().text_color(primary_text))
        )
        .child(
            kui_ui::div(ui).id_u64(book_eid).role(kgpui::Role.Button).aria_label(book_lbl)
                .aria_toggled(if st.booked { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(0).h(44.0).flex_1().min_w_0().px_pad(8.0).rounded(radius)
                .bg(ink.opacity(0.08)).hover_bg(ink.opacity(0.15))
                .focus_ring(ink.opacity(0.85))
                .flex_row().items_center().justify_center().cursor_pointer()
                .child(kui_ui::text_el(ui, book_lbl).text_size(14.0).whitespace_nowrap().text_color(ink))
        );

    kui_ui::div(ui).w_full().px_pad(17.0).pb(16.0).flex_col().gap(14.0)
        .child(kui_ui::text_el(ui, bio).text_size(if zh { 14.0 } else { 13.5 }).line_height(19.6).text_color(secondary))
        .child(stats_row)
        .child(actions_row)
}

fn render(st: State&, ui: kui_ui::Ui&) -> kui_ui::El {
    let body = render_profile_body(st, ui);
    render_with_body(st, ui, body, true, 186.0)
}

var preview_states: State[24] = [State {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let st .= preview_states[ui.preview_slot];
    if kui_ui::begin_demo(ui, "demo:glass_card:session") || st.id_str.len == 0 {
        st = new("profile-card");
    }
    st.subtitle = kui::tr(ui, "Design lead, Lisbon", "设计负责人 · 里斯本");
    st.render(ui)
}
