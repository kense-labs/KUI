// ScrollArea — Constraint-based vertical and horizontal overflow containers with
// wheel/keyboard scrolling, 900ms auto-hiding overlay scrollbar thumb, thumb grab drag,
// and animated 0.22s track-click page jumps.
// Exact 1:1 pure-K port of KUI registry/src/components/scroll_area.rs
// and apps/story/src/family_story/navigation.rs.

namespace kui_scroll_area;

import std;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.draw;
import engine.path;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;

struct HorizontalScrollRegion {
    can_left: bool = false,
    can_right: bool = false,
}

struct ScrollArea {
    id_str: const u8[:],
    height: f32 = 277.0,
    horizontal: bool = false,
    offset: f32 = 0.0,
    content_extent: f32 = 480.0,
    over: bool = false,
    over_track: bool = false,
    hide_pending: bool = false,
    hide_at: f64 = 0.0,
    dragging: bool = false,
    drag_origin: f32 = 0.0,
    drag_start_offset: f32 = 0.0,
    jumping: bool = false,
    jump_target: f32 = 0.0,
    jump_slide: kui_ui::Slide = kui_ui::Slide {},
    bar_slide: kui_ui::Slide = kui_ui::Slide {},
    thick_slide: kui_ui::Slide = kui_ui::Slide {},
    slides_init: bool = false,
    measured_view: f32 = 0.0,
    measured_content: f32 = 0.0,
}

fn new(id: const u8[:], height: f32 = 277.0, horizontal: bool = false, content_extent: f32 = 480.0) -> ScrollArea {
    ScrollArea {
        id_str: id,
        height: max(1.0, height),
        horizontal: horizontal,
        offset: 0.0,
        content_extent: content_extent,
        jump_slide: kui_ui::slide_new(0.0),
        bar_slide: kui_ui::slide_new(0.0),
        thick_slide: kui_ui::slide_new(0.0),
        slides_init: true,
        ..
    }
}

fn horizontal(sa: ScrollArea) -> ScrollArea {
    var out = sa;
    out.horizontal = true;
    out
}

fn trigger_activity(sa: ScrollArea&, ui: kui_ui::Ui&, rm: bool, now: f64) {
    sa.bar_slide.duration(1.0, 0.12, rm);
    if !sa.over && !sa.over_track && !sa.dragging {
        sa.hide_pending = true;
        sa.hide_at = now + 0.90;
    } else {
        sa.hide_pending = false;
    }
    ui.request_animation_frame();
}

fn render_room_art(ui: kui_ui::Ui&, idx: i64, w: f32, h: f32) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    let wall_hex: u32[6] = [0xd8cec0, 0xc9beae, 0xd4c7b4, 0xc3b9aa, 0xcbc2b7, 0xd1c4b2];
    let floor_hex: u32[6] = [0x8b6e52, 0x7c5f48, 0x9c8266, 0x7b7269, 0x6f6458, 0x866c54];
    let accent_hex: u32[6] = [0x4c6257, 0x6c4c4f, 0x526b7a, 0x61594d, 0x7a654a, 0x4f5c73];

    let wall_c = kui_ui::rgb(wall_hex[idx % 6]);
    let floor_c = kui_ui::rgb(floor_hex[idx % 6]);
    let acc_c = kui_ui::rgb(accent_hex[idx % 6]);

    pb.add_rect(0.0, 0.0, w, h * 0.68);
    pb.fill_into(dl, wall_c);
    pb.reset();
    pb.add_rect(0.0, h * 0.68, w, h * 0.32);
    pb.fill_into(dl, floor_c);

    let wx = w * 0.24;
    let wy = h * 0.14;
    let ww = w * 0.52;
    let wh = h * 0.44;
    pb.reset();
    pb.add_rect(wx, wy, ww, wh);
    pb.fill_into(dl, acc_c.opacity(0.85));

    pb.reset();
    pb.add_rect(wx + 8.0, wy + 8.0, ww - 16.0, wh - 16.0);
    pb.fill_into(dl, kui_ui::rgb(0xf6efe3).opacity(0.65));

    pb.reset();
    pb.add_rect(wx + ww * 0.5 - 1.5, wy, 3.0, wh);
    pb.fill_into(dl, wall_c);
    pb.reset();
    pb.add_rect(wx, wy + wh * 0.5 - 1.5, ww, 3.0);
    pb.fill_into(dl, wall_c);

    pb.reset();
    pb.move_to(kui_ui::point(wx + 8.0, h * 0.68));
    pb.line_to(kui_ui::point(wx + ww - 8.0, h * 0.68));
    pb.line_to(kui_ui::point(w * 0.88, h));
    pb.line_to(kui_ui::point(w * 0.28, h));
    pb.close();
    pb.fill_into(dl, kui_ui::rgb(0xfff7e8).opacity(0.24));

    pb.reset();
    pb.add_rect(w * 0.14, h * 0.62, w * 0.22, h * 0.14);
    pb.fill_into(dl, acc_c);

    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn fit_w(vw: f32, ideal: f32) -> f32 {
    max(1.0, min(vw - 24.0, ideal))
}

fn render(sa: ScrollArea&, ui: kui_ui::Ui&, view_span: f32, content: kui_ui::El) -> kui_ui::El {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();

    let base = kui_ui::eid_hash(sa.id_str);
    let view_id = kui_ui::eid_child(base, "viewport");
    let content_id = kui_ui::eid_child(base, "content");
    let track_id = kui_ui::eid_child(base, "track");

    if !sa.slides_init {
        sa.slides_init = true;
        sa.bar_slide.reset(0.0);
        sa.thick_slide.reset(0.0);
        sa.jump_slide.reset(sa.offset);
    }

    let view_b = ui.bounds_of(view_id);
    let content_b = ui.bounds_of(content_id);
    let track_b = ui.bounds_of(track_id);

    if sa.horizontal {
        if view_b.size.width > 1.0 { sa.measured_view = view_b.size.width; }
        if content_b.size.width > 1.0 { sa.measured_content = content_b.size.width; }
    } else {
        if view_b.size.height > 1.0 { sa.measured_view = view_b.size.height; }
        if content_b.size.height > 1.0 { sa.measured_content = content_b.size.height; }
    }

    let eff_view = if view_span > 1.0 { view_span } else if sa.measured_view > 1.0 { sa.measured_view } else { sa.height };
    let eff_content = if sa.content_extent > 1.0 {
        max(sa.content_extent, sa.measured_content)
    } else {
        sa.measured_content
    };
    let max_off = max(0.0, eff_content - eff_view);
    sa.offset = kui_ui::clampf(sa.offset, 0.0, max_off);

    // 1. Step active animated track-click jump (0.22s Slide)
    if sa.jumping {
        let jv, jact = sa.jump_slide.value(rm);
        if abs(sa.jump_target - jv) < 0.1 || !jact {
            sa.offset = kui_ui::clampf(sa.jump_target, 0.0, max_off);
            sa.jumping = false;
        } else {
            sa.offset = kui_ui::clampf(jv, 0.0, max_off);
            ui.request_animation_frame();
        }
    }

    // 2. Hover state across entire viewport (including interactive children inside view_b) & rail
    let over_view_now = ui.is_hovered(view_id) || (view_b.size.width > 1.0 && view_b.contains(ui.mouse_pos));
    let over_track_now = ui.is_hovered(track_id) || (track_b.size.width > 1.0 && track_b.contains(ui.mouse_pos));

    if over_view_now != sa.over {
        sa.over = over_view_now;
        trigger_activity(sa, ui, rm, now);
    }
    if over_track_now != sa.over_track {
        sa.over_track = over_track_now;
        sa.thick_slide.duration(if over_track_now || sa.dragging { 1.0 } else { 0.0 }, 0.12, rm);
        trigger_activity(sa, ui, rm, now);
    }

    // 3. Wheel events (both horizontal dx and vertical dy, working over any descendant)
    if (over_view_now || over_track_now) && max_off > 0.0 {
        var wheel_dx: f32 = 0.0;
        var wheel_dy: f32 = 0.0;
        var ei: i64 = 0;
        while ei < ui.events.len {
            let item = ui.events[ei];
            if item.kind == kui_ui::UiEventKind.MouseWheel {
                wheel_dx += item.dx;
                wheel_dy += item.dy;
            }
            ei += 1;
        }
        let delta = if sa.horizontal {
            if abs(wheel_dx) > 0.001 { wheel_dx } else { wheel_dy }
        } else {
            wheel_dy
        };
        if abs(delta) > 0.01 {
            sa.jumping = false;
            sa.offset = kui_ui::clampf(sa.offset - delta * 28.0, 0.0, max_off);
            trigger_activity(sa, ui, rm, now);
        }
    }

    // 4. Keyboard scrolling when viewport focused (PageDown/PageUp step by 1.0 * sa.height matching Rust)
    if ui.is_focused(view_id) && max_off > 0.0 {
        var key_scrolled = false;
        if ui.key_pressed_named("Home") {
            sa.jumping = false;
            sa.offset = 0.0;
            key_scrolled = true;
        } else if ui.key_pressed_named("End") {
            sa.jumping = false;
            sa.offset = max_off;
            key_scrolled = true;
        } else if ui.key_pressed_named("PageDown") {
            sa.jumping = false;
            sa.offset = min(max_off, sa.offset + sa.height);
            key_scrolled = true;
        } else if ui.key_pressed_named("PageUp") {
            sa.jumping = false;
            sa.offset = max(0.0, sa.offset - sa.height);
            key_scrolled = true;
        }
        if key_scrolled {
            trigger_activity(sa, ui, rm, now);
        }
    }

    // 5. Scrollbar geometry (min 12px thumb, proportional length / (length + max))
    let length = if sa.horizontal {
        if track_b.size.width > 1.0 { track_b.size.width } else { eff_view }
    } else {
        if track_b.size.height > 1.0 { track_b.size.height } else { eff_view }
    };
    let thumb_len = if length + max_off > 0.0 && max_off > 0.0 {
        min(length, max(12.0, length * (length / (length + max_off))))
    } else {
        0.0
    };
    let travel = max(0.0, length - thumb_len);

    // 6. Track mouse-down: grab thumb at anchor offset OR animate 0.9-page jump over 0.22s
    if max_off > 0.0 && track_b.size.width > 0.5 && track_b.size.height > 0.5 {
        var ei: i64 = 0;
        while ei < ui.events.len {
            let item = ui.events[ei];
            if item.kind == kui_ui::UiEventKind.MouseDown && item.button == 1 && track_b.contains(kui_ui::point(item.x, item.y)) {
                let coord = if sa.horizontal { item.x - track_b.origin.x } else { item.y - track_b.origin.y };
                let thumb_start = travel * (sa.offset / max_off);
                if coord >= thumb_start && coord <= thumb_start + thumb_len {
                    sa.jumping = false;
                    sa.dragging = true;
                    sa.drag_origin = coord;
                    sa.drag_start_offset = sa.offset;
                    sa.thick_slide.duration(1.0, 0.12, rm);
                } else {
                    let step = length * (if coord < thumb_start { -0.9 } else { 0.9 });
                    let target = kui_ui::clampf(sa.offset + step, 0.0, max_off);
                    sa.jumping = true;
                    sa.jump_target = target;
                    sa.jump_slide.reset(sa.offset);
                    sa.jump_slide.duration(target, 0.22, rm);
                }
                trigger_activity(sa, ui, rm, now);
            } else if item.kind == kui_ui::UiEventKind.MouseUp && item.button == 1 && sa.dragging {
                sa.dragging = false;
                sa.thick_slide.duration(if sa.over_track { 1.0 } else { 0.0 }, 0.12, rm);
                trigger_activity(sa, ui, rm, now);
            }
            ei += 1;
        }
    }

    if sa.dragging {
        if !ui.mouse_down_left {
            sa.dragging = false;
            sa.thick_slide.duration(if sa.over_track { 1.0 } else { 0.0 }, 0.12, rm);
            trigger_activity(sa, ui, rm, now);
        } else if travel > 0.0 && max_off > 0.0 {
            let coord = if sa.horizontal { ui.mouse_pos.x - track_b.origin.x } else { ui.mouse_pos.y - track_b.origin.y };
            sa.offset = kui_ui::clampf(sa.drag_start_offset + (coord - sa.drag_origin) * (max_off / travel), 0.0, max_off);
            ui.request_animation_frame();
        }
    }

    // 7. 900ms auto-hide timer (fades bar out to 0.0 over 0.16s when idle)
    if sa.hide_pending {
        if sa.over || sa.over_track || sa.dragging {
            sa.hide_pending = false;
        } else if now >= sa.hide_at {
            sa.hide_pending = false;
            sa.bar_slide.duration(0.0, 0.16, rm);
            ui.request_animation_frame();
        } else {
            ui.request_animation_frame();
        }
    }

    let bar_raw, bar_active = sa.bar_slide.value(rm);
    let thick_raw, thick_active = sa.thick_slide.value(rm);
    let strength = kui_ui::clamp01(bar_raw);
    let thick_t = kui_ui::clamp01(thick_raw);
    if bar_active || thick_active { ui.request_animation_frame(); }

    var shifted = kui_ui::div(ui).id_u64(content_id).relative();
    if sa.horizontal {
        shifted = shifted.flex_row().flex_none().left(-sa.offset).child(content);
    } else {
        shifted = shifted.flex_col().w_full().top(-sa.offset).child(content);
    }

    let viewport = kui_ui::div(ui)
        .id_u64(view_id)
        .tab_index(0)
        .size_full()
        .overflow_hidden()
        .focus_ring(p.focus)
        .child(shifted);

    var root = kui_ui::div(ui)
        .id_u64(base)
        .relative()
        .w_full()
        .h(sa.height)
        .overflow_hidden()
        .child(viewport);

    if max_off > 0.5 {
        let thumb_thick = 3.0 + 2.0 * thick_t;
        let pos = travel * (sa.offset / max_off);

        if sa.horizontal {
            var rail = kui_ui::div(ui)
                .id_u64(track_id)
                .absolute().left(0.0).right(0.0).bottom(0.0).h(9.0)
                .cursor_pointer();
            if strength > 0.005 {
                rail = rail.child(
                    kui_ui::div(ui)
                        .absolute().left(pos).bottom(1.0)
                        .w(thumb_len).h(thumb_thick)
                        .rounded(1.5)
                        .bg(p.faint.opacity(0.58 * strength))
                );
            }
            root = root.child(rail);
        } else {
            var rail = kui_ui::div(ui)
                .id_u64(track_id)
                .absolute().top(0.0).bottom(0.0).right(0.0).w(9.0)
                .cursor_pointer();
            if strength > 0.005 {
                rail = rail.child(
                    kui_ui::div(ui)
                        .absolute().top(pos).right(1.0)
                        .w(thumb_thick).h(thumb_len)
                        .rounded(1.5)
                        .bg(p.faint.opacity(0.58 * strength))
                );
            }
            root = root.child(rail);
        }
    }

    root
}

// --- Session-Isolated Preview Demo (previews[16] + begin_demo) ---

struct ScrollDemoState {
    v_area: ScrollArea = ScrollArea { id_str: "scroll-activity" },
    h_area: ScrollArea = ScrollArea { id_str: "scroll-rooms", horizontal: true },
}

var demo_previews: ScrollDemoState[16] = [ScrollDemoState {}; 16];

let DEMO_KEYS: (const u8[:])[16] = [
    "demo:scroll-area:0", "demo:scroll-area:1", "demo:scroll-area:2", "demo:scroll-area:3",
    "demo:scroll-area:4", "demo:scroll-area:5", "demo:scroll-area:6", "demo:scroll-area:7",
    "demo:scroll-area:8", "demo:scroll-area:9", "demo:scroll-area:10", "demo:scroll-area:11",
    "demo:scroll-area:12", "demo:scroll-area:13", "demo:scroll-area:14", "demo:scroll-area:15",
];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let st .= demo_previews[slot];
    if ui.begin_demo(DEMO_KEYS[slot]) {
        st.v_area = new("scroll-activity", 277.0, false, 12.0 * 40.0);
        st.h_area = new("scroll-rooms", 277.0, true, 6.0 * 167.0 + 5.0 * 8.0);
    }

    let initials: const u8[:][12] = ["EC", "MJ", "CN", "DK", "SR", "JB", "OB", "RS", "HW", "MA", "NC", "LZ"];
    let texts_en: const u8[:][12] = [
        "Emma approved the onboarding update",
        "Marcus merged the checkout fix",
        "Chloe shared the retention report",
        "Daniel rotated the staging API keys",
        "Sofia moved the review to Thursday",
        "Jasmine commented on the pricing page",
        "Olivia increased the worker pool",
        "Ryan closed the renewal",
        "Hannah resolved the queue",
        "Mateo published a mobile build",
        "Nathan scheduled planning",
        "Ava launched the campaign",
    ];
    let texts_zh: const u8[:][12] = [
        "艾玛批准了入门流程更新",
        "马库斯合并了结账修复",
        "克洛伊分享了留存报告",
        "丹尼尔轮换了预发布密钥",
        "索菲娅将评审调整到周四",
        "杰丝敏评论了定价页",
        "奥利维娅扩容了工作节点",
        "瑞安完成了续约",
        "汉娜处理完了队列",
        "马特奥发布了移动端构建",
        "内森安排了规划会议",
        "艾娃启动了推广活动",
    ];
    let times: const u8[:][12] = ["2m", "9m", "21m", "38m", "1h", "1h", "2h", "3h", "4h", "5h", "6h", "1d"];
    let colors: u32[6] = [0x725784, 0x547890, 0x8f6f47, 0x547260, 0xad666f, 0x606d93];

    let rooms_en: const u8[:][6] = ["Interior", "Drawing room", "Kitchen", "Pantheon", "Church", "Synagogue"];
    let rooms_zh: const u8[:][6] = ["室内", "会客厅", "厨房", "万神殿", "教堂", "会堂"];

    var act_list = kui_ui::div(ui).w_full().flex_col();
    var i: i64 = 0;
    while i < 12 {
        act_list = act_list.child(
            kui_ui::div(ui)
                .w_full().h(40.0).flex_none().px_pad(8.0)
                .flex_row().items_center().gap(8.0)
                .child(
                    kui_ui::div(ui).size(26.0).flex_none().rounded_full().bg(kui_ui::rgb(colors[i % 6]))
                        .flex_row().items_center().justify_center()
                        .child(kui_ui::text_el(ui, initials[i]).text_size(10.0).font_medium().text_color(kgpui::white()).whitespace_nowrap())
                )
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, texts_en[i], texts_zh[i]))
                        .text_size(13.0).text_color(p.ink).flex_1().min_w(0.0).truncate()
                )
                .child(
                    kui_ui::text_el(ui, times[i]).text_size(11.0).text_color(p.faint).flex_none().whitespace_nowrap()
                )
        );
        i += 1;
    }

    let museum_lbl = kui::tr(ui, "Museum collection", "博物馆馆藏");
    var room_strip = kui_ui::div(ui).flex_row().items_start().gap(8.0);
    var j: i64 = 0;
    while j < 6 {
        room_strip = room_strip.child(
            kui_ui::div(ui).w(167.0).flex_none().flex_col().gap(4.0)
                .child(
                    kui_ui::div(ui).w(167.0).h(216.0).rounded(r).overflow_hidden()
                        .child(render_room_art(ui, j, 167.0, 216.0))
                )
                .child(kui_ui::text_el(ui, kui::tr(ui, rooms_en[j], rooms_zh[j])).text_size(13.0).font_medium().text_color(p.ink).whitespace_nowrap())
                .child(kui_ui::text_el(ui, museum_lbl).text_size(11.0).text_color(p.secondary).whitespace_nowrap())
        );
        j += 1;
    }

    let desktop = ui.viewport_w >= 580.0;
    let total_w = if desktop { fit_w(ui.viewport_w, 720.0) } else { fit_w(ui.viewport_w, 520.0) };
    let h_view_span = if desktop { max(1.0, (total_w - 12.0) * 0.5 - 24.0) } else { max(1.0, total_w - 24.0) };

    let v_el = st.v_area.render(ui, 277.0, act_list);
    let h_el = st.h_area.render(ui, h_view_span, room_strip);

    var panel_a = kui_ui::div(ui)
        .min_w(0.0).p(12.0)
        .rounded(r).bg(p.panel).border_1().border_color(p.line).overflow_hidden()
        .flex_col().gap(8.0)
        .child(kui_ui::text_el(ui, kui::tr(ui, "Activity", "动态")).text_size(14.0).font_medium().text_color(p.ink))
        .child(v_el);
    if desktop { panel_a = panel_a.flex_1(); }

    var panel_b = kui_ui::div(ui)
        .min_w(0.0).p(12.0)
        .rounded(r).bg(p.panel).border_1().border_color(p.line).overflow_hidden()
        .flex_col().gap(8.0)
        .child(kui_ui::text_el(ui, kui::tr(ui, "Rooms", "房间")).text_size(14.0).font_medium().text_color(p.ink))
        .child(h_el);
    if desktop { panel_b = panel_b.flex_1(); }

    var blocks = kui_ui::div(ui).w(total_w).min_w(0.0).gap(12.0);
    if desktop {
        blocks = blocks.flex_row().items_stretch();
    } else {
        blocks = blocks.flex_col();
    }
    blocks.child(panel_a).child(panel_b)
}
