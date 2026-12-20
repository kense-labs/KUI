// CardToArticle — Responsive editorial photo story grid that expands via shared-element
// morph into a scrollable, pull-to-dismiss & keyboard-accessible reading sheet.
// Source-to-source pure-K port of KUI registry/src/components/card_to_article.rs
// and apps/story/src/extra_story/card_to_article.rs.

namespace kui_card_to_article;

import std;
import math;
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

let DRAG_DISMISS: f32 = 100.0;
let FLICK_SPEED: f32 = 780.0;

struct ArticleStory {
    id: const u8[:] = "",
    title: const u8[:] = "",
    alt: const u8[:] = "",
    tag: const u8[:] = "",
    meta: const u8[:] = "",
    opening: const u8[:] = "",
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn story_for(ui: const kui_ui::Ui&, idx: i64) -> ArticleStory {
    if idx == 0 {
        return ArticleStory {
            id: "pool-house",
            title: kui::tr(ui, "A pool house built for bright summers", "为明亮夏日建造的泳池住宅"),
            alt: kui::tr(ui, "A glass house reflected in a pool", "倒映在泳池里的玻璃住宅"),
            tag: kui::tr(ui, "Case study", "案例"),
            meta: kui::tr(ui, "5 min read", "阅读约 5 分钟"),
            opening: kui::tr(
                ui,
                "Deep terraces shade the rooms before the afternoon sun reaches the glass. The pool sets the distance between the garden and the building.",
                "宽阔的露台挡住下午照向玻璃的阳光。泳池把花园与住宅隔开，留下足够的空间。",
            ),
        };
    }
    if idx == 1 {
        return ArticleStory {
            id: "lisbon-tram",
            title: kui::tr(ui, "Across Lisbon by tram", "乘电车穿越里斯本"),
            alt: kui::tr(ui, "A yellow tram between tiled buildings", "瓷砖建筑之间的黄色电车"),
            tag: kui::tr(ui, "Travel", "旅行"),
            meta: kui::tr(ui, "4 min read", "阅读约 4 分钟"),
            opening: kui::tr(
                ui,
                "The first tram rounds the corner before the cafés open. A short ride traces the slope of the hill from the old streets to the river.",
                "第一班电车在咖啡店开门前转过街角。短短一程，沿着山坡从旧街一路开向河边。",
            ),
        };
    }
    if idx == 2 {
        return ArticleStory {
            id: "dinner-menu",
            title: kui::tr(ui, "A menu for the day's catch", "随当天渔获变化的菜单"),
            alt: kui::tr(ui, "A plated meal on a wood table", "木桌上的一盘菜"),
            tag: kui::tr(ui, "Changelog", "更新"),
            meta: kui::tr(ui, "2 min read", "阅读约 2 分钟"),
            opening: kui::tr(
                ui,
                "The kitchen rewrites the menu each morning. Ingredients that arrive in small batches can sell out before the last seating.",
                "厨房每天早上重写菜单。数量不多的食材，可能在最后一桌客人到来之前就卖完。",
            ),
        };
    }
    ArticleStory {
        id: "atlantic-seasons",
        title: kui::tr(ui, "A coast that changes with the seasons", "随季节变换的大西洋海岸"),
        alt: kui::tr(ui, "Atlantic waves breaking at sunset", "日落时拍打礁石的大西洋海浪"),
        tag: kui::tr(ui, "Essay", "随笔"),
        meta: kui::tr(ui, "6 min read", "阅读约 6 分钟"),
        opening: kui::tr(
            ui,
            "In summer the path stays open until dusk. By autumn the water moves higher up the cliffs and the same walk feels completely different.",
            "夏天，小径直到黄昏仍可通行。入秋后，海浪拍得更高，同一条路也有了完全不同的感受。",
        ),
    }
}

// Bespoke vector scenes representing the 4 upstream editorial photographs.
fn render_story_artwork(ui: kui_ui::Ui&, idx: i64, w: f32, h: f32) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let art_idx = idx % 4;

    if art_idx == 0 {
        pb.add_rect(0.0, 0.0, w, h * 0.56);
        pb.fill_into(dl, kui_ui::rgb(0x6ba7c9));
        pb.reset(); pb.add_rect(0.0, h * 0.54, w, h * 0.46); pb.fill_into(dl, kui_ui::rgb(0x287893));
        pb.reset(); pb.add_rect(w * 0.08, h * 0.46, w * 0.84, h * 0.10); pb.fill_into(dl, kui_ui::rgb(0xd8ccb7));
        pb.reset(); pb.add_rect(w * 0.14, h * 0.22, w * 0.72, h * 0.055); pb.fill_into(dl, kui_ui::rgb(0x2d3237));
        pb.reset(); pb.add_rect(w * 0.18, h * 0.275, w * 0.64, h * 0.19); pb.fill_into(dl, kui_ui::rgb(0xe8c48d));
        for bi in 0..4 {
            let bx = w * (0.18 + bi * 0.16);
            pb.reset(); pb.add_rect(bx, h * 0.275, 2.5, h * 0.19); pb.fill_into(dl, kui_ui::rgb(0x1f252a));
        }
        for ri in 0..6 {
            let ry = h * (0.62 + ri * 0.055);
            pb.reset(); pb.add_rect(w * (0.16 + (ri % 2) * 0.05), ry, w * 0.62, 2.4);
            pb.fill_into(dl, kui_ui::rgb(0x9be2ec).opacity(0.32));
        }
    } else if art_idx == 1 {
        pb.add_rect(0.0, 0.0, w, h); pb.fill_into(dl, kui_ui::rgb(0x88b4cc));
        pb.reset(); pb.add_rect(0.0, h * 0.05, w * 0.34, h * 0.80); pb.fill_into(dl, kui_ui::rgb(0xd17e5b));
        pb.reset(); pb.add_rect(w * 0.68, h * 0.08, w * 0.32, h * 0.78); pb.fill_into(dl, kui_ui::rgb(0xe6dcc8));
        pb.reset();
        pb.move_to(kgpui::Point { x: w * 0.30, y: h * 0.48 });
        pb.line_to(kgpui::Point { x: w * 0.72, y: h * 0.48 });
        pb.line_to(kgpui::Point { x: w, y: h });
        pb.line_to(kgpui::Point { x: 0.0, y: h });
        pb.close();
        pb.fill_into(dl, kui_ui::rgb(0x5d5852));
        pb.reset(); pb.add_rounded_rect(w * 0.34, h * 0.28, w * 0.32, h * 0.44, 10.0, 10.0); pb.fill_into(dl, kui_ui::rgb(0xf2be24));
        pb.reset(); pb.add_rounded_rect(w * 0.37, h * 0.33, w * 0.26, h * 0.16, 4.0, 4.0); pb.fill_into(dl, kui_ui::rgb(0x2a3540));
        pb.reset(); pb.add_rect(w * 0.34, h * 0.51, w * 0.32, h * 0.05); pb.fill_into(dl, kui_ui::rgb(0xfaf6ec));
        pb.reset(); pb.add_circle(w * 0.50, h * 0.62, w * 0.032, 16); pb.fill_into(dl, kui_ui::rgb(0xfff4c2));
    } else if art_idx == 2 {
        pb.add_rect(0.0, 0.0, w, h); pb.fill_into(dl, kui_ui::rgb(0x6b472f));
        for gi in 0..7 {
            pb.reset(); pb.add_rect(0.0, h * (gi * 0.15), w, 2.0);
            pb.fill_into(dl, kui_ui::rgb(0x4f3320).opacity(0.45));
        }
        pb.reset(); pb.add_ellipse(w * 0.52, h * 0.52, w * 0.33, h * 0.38, 28); pb.fill_into(dl, kui_ui::rgb(0x2e1c11).opacity(0.45));
        pb.reset(); pb.add_ellipse(w * 0.50, h * 0.48, w * 0.32, h * 0.37, 28); pb.fill_into(dl, kui_ui::rgb(0xf0eadf));
        pb.reset(); pb.add_ellipse(w * 0.50, h * 0.48, w * 0.24, h * 0.27, 24); pb.fill_into(dl, kui_ui::rgb(0xe3d9c8));
        pb.reset(); pb.add_rounded_rect(w * 0.35, h * 0.38, w * 0.30, h * 0.15, 14.0, 14.0); pb.fill_into(dl, kui_ui::rgb(0xd4844a));
        pb.reset(); pb.add_circle(w * 0.42, h * 0.56, w * 0.045, 14); pb.fill_into(dl, kui_ui::rgb(0x528a52));
        pb.reset(); pb.add_circle(w * 0.59, h * 0.55, w * 0.038, 14); pb.fill_into(dl, kui_ui::rgb(0xe8c547));
    } else {
        let bands = 10;
        let sky_top = kui_ui::rgb(0x2b3654);
        let sky_hor = kui_ui::rgb(0xe88d67);
        for bi in 0..bands {
            let t = (bi as f32) / bands;
            let col = kui_ui::mix_color(sky_top, sky_hor, t);
            pb.reset(); pb.add_rect(0.0, t * h * 0.55, w, h * 0.55 / bands + 1.0); pb.fill_into(dl, col);
        }
        pb.reset(); pb.add_circle(w * 0.64, h * 0.46, w * 0.12, 22); pb.fill_into(dl, kui_ui::rgb(0xffdfa3).opacity(0.85));
        pb.reset(); pb.add_rect(0.0, h * 0.52, w, h * 0.48); pb.fill_into(dl, kui_ui::rgb(0x243b52));
        pb.reset();
        pb.move_to(kgpui::Point { x: 0.0, y: h * 0.32 });
        pb.line_to(kgpui::Point { x: w * 0.28, y: h * 0.44 });
        pb.line_to(kgpui::Point { x: w * 0.42, y: h * 0.58 });
        pb.line_to(kgpui::Point { x: 0.0, y: h * 0.68 });
        pb.close();
        pb.fill_into(dl, kui_ui::rgb(0x1f2229));
        for wi in 0..5 {
            let wy = h * (0.60 + wi * 0.08);
            pb.reset();
            pb.move_to(kgpui::Point { x: w * 0.10, y: wy });
            pb.quad_to(kgpui::Point { x: w * 0.55, y: wy - 5.0 }, kgpui::Point { x: w * 0.94, y: wy + 2.0 });
            pb.stroke_into(dl, 2.2, kui_ui::rgb(0xf7c9a1).opacity(0.50), true);
        }
    }

    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn render_hero(ui: kui_ui::Ui&, story: ArticleStory, idx: i64, width: f32, aspect: f32, radius: f32, is_sheet: bool) -> kui_ui::El {
    let h_px = width / max(0.4, aspect);
    // Exact Rust hero typography & scrim tokens
    let title_sz = kui_ui::clampf(width * 0.074, 14.0, 52.0);
    let meta_sz = kui_ui::clampf(width * 0.034, 10.0, 20.0);
    let tag_sz = kui_ui::clampf(width * 0.032, 10.0, 22.0);

    var title_el = kui_ui::text_el(ui, story.title)
        .text_size(title_sz)
        .line_height(title_sz * 1.1)
        .font_semibold()
        .text_color(kgpui::white());
    if is_sheet {
        title_el = title_el.role(kgpui::Role.Heading).aria_label(story.title);
    }

    var el = kui_ui::div(ui)
        .relative()
        .w(width)
        .h(h_px)
        .flex_none()
        .overflow_hidden()
        .bg(kui_ui::rgb(0x343434))
        .child(
            kui_ui::div(ui)
                .role(kgpui::Role.Image)
                .aria_label(if story.alt.len > 0 { story.alt } else { story.title })
                .absolute()
                .inset_0()
                .child(render_story_artwork(ui, idx, width, h_px)),
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .right(0.0)
                .bottom(0.0)
                .h(h_px * 0.60)
                .bg_gradient(kgpui::transparent_black(), kgpui::black().opacity(0.90), 1.5708),
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(width * 0.05)
                .top(width * 0.05)
                .rounded_full()
                .bg(kgpui::white().opacity(0.82))
                .px_pad(max(8.0, width * 0.036))
                .py_pad(max(3.0, width * 0.011))
                .child(
                    kui_ui::text_el(ui, story.tag)
                        .text_size(tag_sz)
                        .line_height(tag_sz * 1.4)
                        .font_medium()
                        .whitespace_nowrap()
                        .text_color(kui_ui::rgb(0x181818)),
                ),
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(width * 0.055)
                .right(width * 0.055)
                .bottom(width * 0.05)
                .flex_col()
                .gap(max(2.0, width * 0.014))
                .child(title_el)
                .child(
                    kui_ui::text_el(ui, story.meta)
                        .text_size(meta_sz)
                        .line_height(meta_sz * 1.4)
                        .text_color(kgpui::white().opacity(0.77)),
                ),
        );

    if is_sheet {
        el = el.rounded_tl(radius).rounded_tr(radius);
    } else {
        el = el.rounded(radius);
    }
    el
}

fn should_dismiss_pull(raw: f32, speed: f32, age_ms: f64) -> bool {
    raw >= DRAG_DISMISS || (raw >= 18.0 && speed >= FLICK_SPEED && age_ms < 90.0)
}

struct State {
    id_str: const u8[:] = "card-to-article",
    selected: i64 = -1, // -1 = grid, 0..n-1 = opened article
    shown: i64 = -1,
    controlled: bool = false,
    aspect: f32 = 4.0 / 3.0,
    close_label: const u8[:] = "",
    movement: kui_ui::Slide = kui_ui::Slide {},
    pull: kui_ui::Slide = kui_ui::Slide {},
    scroll_y: f32 = 0.0,
    close_scroll_from: f32 = 0.0,
    close_scroll_start_t: f32 = 1.0,
    closing_scroll: bool = false,
    // Pull-to-dismiss drag tracking
    dragging: bool = false,
    drag_start_x: f32 = 0.0,
    drag_start_y: f32 = 0.0,
    drag_last_y: f32 = 0.0,
    drag_last_secs: f64 = -1.0,
    drag_speed: f32 = 0.0,
    drag_raw: f32 = 0.0,
    // Last emitted value change (for controlled-mode hosts & tests)
    event_emitted: bool = false,
    event_value: i64 = -1,
    // Optional custom stories (when empty, 4 built-in bilingual stories are used)
    custom_items: ArticleStory[..8] = [],
}

fn new(id: const u8[:] = "card-to-article") -> State {
    State {
        id_str: id,
        selected: -1,
        shown: -1,
        controlled: false,
        aspect: 4.0 / 3.0,
        close_label: "",
        movement: kui_ui::slide_new(0.0),
        pull: kui_ui::slide_new(0.0),
        ..
    }
}

fn with_aspect_ratio(st: State, ratio: f32) -> State {
    var out = st;
    if ratio > 0.0 {
        out.aspect = kui_ui::clampf(ratio, 0.4, 4.0);
    }
    out
}

fn with_close_label(st: State, lbl: const u8[:]) -> State {
    var out = st;
    out.close_label = lbl;
    out
}

fn with_items(st: State, items: const ArticleStory[:]) -> State {
    var out = st;
    let n = min(8, items.len);
    out.custom_items.resize(n, ArticleStory {});
    var i: i64 = 0;
    while i < n {
        out.custom_items[i] = items[i];
        i += 1;
    }
    out
}

fn with_default_value(st: State, idx: i64) -> State {
    var out = st;
    out.selected = idx;
    out.shown = idx;
    out.movement.reset(if idx >= 0 { 1.0 } else { 0.0 });
    out
}

fn with_value(st: State, idx: i64) -> State {
    var out = with_default_value(st, idx);
    out.controlled = true;
    out
}

fn item_count(st: const State&) -> i64 {
    if st.custom_items.len > 0 { return st.custom_items.len; }
    4
}

fn get_item(st: const State&, ui: const kui_ui::Ui&, idx: i64) -> ArticleStory {
    if st.custom_items.len > 0 {
        var k = idx;
        if k < 0 { k = 0; }
        if k >= st.custom_items.len { k = st.custom_items.len - 1; }
        return st.custom_items[k];
    }
    story_for(ui, idx)
}

fn apply_change(st: State&, next: i64, ui: kui_ui::Ui&, base: u64) {
    let reduced = is_reduced(ui);
    if next == st.selected { return; }
    let prev = st.selected;
    if next >= 0 {
        let reopen = st.shown == next && st.selected < 0;
        if !reopen {
            st.scroll_y = 0.0;
            st.pull.reset(0.0);
            st.movement.reset(0.0);
        }
        st.shown = next;
        st.closing_scroll = false;
        st.movement.duration(1.0, 0.46, reduced);
        ui.set_focus(kui_ui::eid_child(base, "article-close"), true);
    } else {
        let cur_t, _ = st.movement.value(reduced);
        st.close_scroll_from = st.scroll_y;
        st.close_scroll_start_t = max(0.001, cur_t);
        st.closing_scroll = true;
        st.movement.duration(0.0, 0.34, reduced);
        st.pull.duration(0.0, 0.30, reduced);
        if prev >= 0 {
            ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "article-card"), prev), true);
        }
    }
    st.selected = next;
    st.dragging = false;
    st.drag_raw = 0.0;
    ui.request_animation_frame();
}

fn set_value(st: State&, next: i64, ui: kui_ui::Ui&) {
    let base = kui_ui::eid_hash(st.id_str);
    apply_change(st, next, ui, base);
}

fn request_change(st: State&, next: i64, ui: kui_ui::Ui&, base: u64) {
    if st.selected == next { return; }
    st.event_emitted = true;
    st.event_value = next;
    if !st.controlled {
        apply_change(st, next, ui, base);
    }
}

fn render(st: State&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let reduced = is_reduced(ui);
    let _zh = is_zh(ui);
    let radius = kui::surface_radius();
    let base = kui_ui::eid_hash(st.id_str);
    let close_eid = kui_ui::eid_child(base, "article-close");
    let backdrop_eid = kui_ui::eid_child(base, "article-backdrop");
    let reading_eid = kui_ui::eid_child(base, "article-reading");
    let hero_eid = kui_ui::eid_child(base, "article-hero");
    let n_items = item_count(st);
    let now = kui_ui::now_secs();
    st.event_emitted = false;

    // Responsive grid & sheet geometry (Rust breakpoint: 520px)
    let narrow = ui.viewport_w < 520.0;
    let cols: i64 = if narrow { 1 } else { 2 };
    let gap: f32 = if narrow { 12.0 } else { 16.0 };
    let grid_pad: f32 = if narrow { 16.0 } else { 24.0 };
    let grid_w = min(560.0, max(280.0, ui.viewport_w - grid_pad * 2.0));
    let card_w = if cols == 1 { grid_w } else { (grid_w - gap) * 0.5 };
    let card_h = card_w / st.aspect;

    let sheet_side: f32 = if narrow { 8.0 } else { 12.0 };
    let sheet_inset: f32 = if narrow { 12.0 } else { 24.0 };
    let sheet_w = min(680.0, max(280.0, ui.viewport_w - sheet_side * 2.0));
    let sheet_h = max(240.0, ui.viewport_h - sheet_inset * 2.0);
    let est_body_h: f32 = 520.0;
    let max_scroll = max(120.0, (sheet_w / st.aspect) + est_body_h - sheet_h);

    // Inspect frame pointer & keyboard events
    var mouse_down_ev = false;
    var mouse_up_ev = false;
    var mouse_cancelled = false;
    var down_x: f32 = ui.mouse_pos.x;
    var down_y: f32 = ui.mouse_pos.y;
    var tab_pressed = false;
    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 {
            mouse_down_ev = true;
            down_x = ev.x;
            down_y = ev.y;
        } else if ev.kind == kui_ui::UiEventKind.MouseUp && ev.button == 1 {
            mouse_up_ev = true;
            if ev.cancelled { mouse_cancelled = true; }
        } else if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kn = ui.event_key_name(ev);
            if kn == "Tab" {
                tab_pressed = true;
            }
        }
        ev_i += 1;
    }

    // Process open / close / scroll / pull-to-dismiss events
    if st.selected >= 0 {
        let close_kb = ui.is_focused(close_eid) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space"));
        if ui.was_clicked(close_eid) || close_kb || ui.was_clicked(backdrop_eid) || ui.key_pressed_named("Escape") {
            request_change(st, -1, ui, base);
        } else {
            // Focus trap inside reading modal: close_eid <-> reading_eid
            if tab_pressed {
                if ui.focused_eid == close_eid {
                    ui.set_focus(reading_eid, true);
                } else {
                    ui.set_focus(close_eid, true);
                }
            }

            // Keyboard scrolling inside reading sheet
            let page_step = max(40.0, sheet_h - 40.0);
            if ui.key_pressed_named("Down") {
                st.scroll_y = kui_ui::clampf(st.scroll_y + 40.0, 0.0, max_scroll);
                ui.request_animation_frame();
            } else if ui.key_pressed_named("Up") {
                st.scroll_y = kui_ui::clampf(st.scroll_y - 40.0, 0.0, max_scroll);
                ui.request_animation_frame();
            } else if ui.key_pressed_named("PageDown") {
                st.scroll_y = kui_ui::clampf(st.scroll_y + page_step, 0.0, max_scroll);
                ui.request_animation_frame();
            } else if ui.key_pressed_named("PageUp") {
                st.scroll_y = kui_ui::clampf(st.scroll_y - page_step, 0.0, max_scroll);
                ui.request_animation_frame();
            } else if ui.key_pressed_named("Home") {
                st.scroll_y = 0.0;
                ui.request_animation_frame();
            } else if ui.key_pressed_named("End") {
                st.scroll_y = max_scroll;
                ui.request_animation_frame();
            }

            // Wheel scrolling + pull-at-top
            let wy = ui.wheel_delta_y();
            if abs(wy) > 0.01 {
                if st.scroll_y <= 0.5 && wy < 0.0 {
                    let pull_raw = kui_ui::clampf(st.drag_raw - wy, 0.0, 240.0);
                    st.drag_raw = pull_raw;
                    st.pull.reset(pull_raw);
                    if pull_raw >= DRAG_DISMISS {
                        request_change(st, -1, ui, base);
                    } else {
                        st.pull.duration(0.0, 0.30, reduced);
                    }
                } else {
                    st.scroll_y = kui_ui::clampf(st.scroll_y + wy, 0.0, max_scroll);
                }
                ui.request_animation_frame();
            }

            // Hero pull-to-dismiss pointer drag (never triggered when clicking close button!)
            let cb = ui.bounds_of(close_eid);
            let hb = ui.bounds_of(hero_eid);
            let on_close = cb.size.width > 1.0 && cb.contains(kui_ui::point(down_x, down_y));
            if mouse_down_ev && !on_close && st.scroll_y <= 0.5 && hb.size.width > 1.0 && hb.contains(kui_ui::point(down_x, down_y)) {
                st.dragging = true;
                st.drag_start_x = down_x;
                st.drag_start_y = down_y;
                st.drag_last_y = down_y;
                st.drag_last_secs = now;
                st.drag_speed = 0.0;
                st.drag_raw = 0.0;
            }
            if st.dragging {
                if ui.mouse_down_left && !mouse_up_ev {
                    let dx = ui.mouse_pos.x - st.drag_start_x;
                    let dy = ui.mouse_pos.y - st.drag_start_y;
                    if dy > 0.0 && abs(dy) >= abs(dx) * 0.75 {
                        let dt = max(0.005, (now - st.drag_last_secs) as f32);
                        let step_dy = ui.mouse_pos.y - st.drag_last_y;
                        if abs(step_dy) > 0.1 {
                            st.drag_speed = step_dy / dt;
                            st.drag_last_y = ui.mouse_pos.y;
                            st.drag_last_secs = now;
                        }
                        st.drag_raw = kui_ui::clampf(dy, 0.0, 240.0);
                        st.pull.reset(st.drag_raw);
                        ui.request_animation_frame();
                    }
                } else {
                    let age_ms = (now - st.drag_last_secs) * 1000.0;
                    if !mouse_cancelled && should_dismiss_pull(st.drag_raw, st.drag_speed, age_ms) {
                        request_change(st, -1, ui, base);
                    } else {
                        st.pull.duration(0.0, 0.30, reduced);
                    }
                    st.dragging = false;
                    st.drag_raw = 0.0;
                    ui.request_animation_frame();
                }
            }
        }
    } else {
        var ci: i64 = 0;
        while ci < n_items {
            let ceid = kui_ui::eid_index(kui_ui::eid_child(base, "article-card"), ci);
            let kb_open = ui.is_focused(ceid) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space"));
            if ui.was_clicked(ceid) || kb_open {
                request_change(st, ci, ui, base);
                break;
            }
            ci += 1;
        }
    }

    let t_raw, anim = st.movement.value(reduced);
    let pull_raw, pull_act = st.pull.value(reduced);
    let t = kui_ui::clamp01(t_raw);
    if anim || pull_act { ui.request_animation_frame(); }
    if st.closing_scroll {
        let ratio = kui_ui::clamp01(t / max(0.001, st.close_scroll_start_t));
        st.scroll_y = st.close_scroll_from * ratio;
    }
    if st.selected < 0 && t <= 0.001 {
        st.shown = -1;
        st.closing_scroll = false;
        st.scroll_y = 0.0;
    }

    // Sync retained scroll offset for reading container
    let r_read .= ui.state_of(reading_eid);
    r_read.scroll_y = st.scroll_y;

    var grid = kui_ui::div(ui)
        .relative()
        .w(grid_w)
        .flex_col()
        .gap(gap);

    let n_rows = (n_items + cols - 1) / cols;
    var row_i: i64 = 0;
    while row_i < n_rows {
        var row_el = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .gap(gap);
        var col_i: i64 = 0;
        while col_i < cols {
            let idx = row_i * cols + col_i;
            if idx < n_items {
                let st_item = get_item(st, ui, idx);
                let ceid = kui_ui::eid_index(kui_ui::eid_child(base, "article-card"), idx);
                row_el = row_el.child(
                    kui_ui::div(ui)
                        .id_u64(ceid)
                        .role(kgpui::Role.Button)
                        .aria_label(st_item.title)
                        .expanded(st.selected == idx)
                        .tab_index(if st.shown >= 0 { -1 } else { 0 })
                        .focus_ring(p.focus)
                        .w(card_w)
                        .h(card_h)
                        .flex_none()
                        .rounded(radius)
                        .overflow_hidden()
                        .cursor_pointer()
                        .opacity(if st.shown == idx { 0.0 } else { 1.0 })
                        .child(render_hero(ui, st_item, idx, card_w, st.aspect, radius, false)),
                );
            }
            col_i += 1;
        }
        grid = grid.child(row_el);
        row_i += 1;
    }

    var wrap = kui_ui::div(ui)
        .relative()
        .w_full()
        .flex_col()
        .items_center()
        .child(grid);

    // Expanded scrollable article reader overlay (sibling backdrop + shared-element morph sheet)
    if st.shown >= 0 && st.shown < n_items {
        let item = get_item(st, ui, st.shown);
        let slot_eid = kui_ui::eid_index(kui_ui::eid_child(base, "article-card"), st.shown);
        let slot_b = ui.bounds_of(slot_eid);

        let pull_px = max(0.0, pull_raw);
        let pull_scale = 1.0 - kui_ui::clampf(pull_px / 850.0, 0.0, 0.18);
        let pull_dy = pull_px * 0.62;

        let target_x = (ui.viewport_w - sheet_w) * 0.5;
        let target_y = sheet_inset;
        let src_x = if slot_b.size.width > 1.0 { slot_b.origin.x } else { (ui.viewport_w - grid_w) * 0.5 + (st.shown % cols) * (card_w + gap) };
        let src_y = if slot_b.size.height > 1.0 { slot_b.origin.y } else { (st.shown / cols) * (card_h + gap) };
        let src_w = if slot_b.size.width > 1.0 { slot_b.size.width } else { card_w };
        let src_h = if slot_b.size.height > 1.0 { slot_b.size.height } else { card_h };

        let morph_t = if reduced { 1.0 } else { t };
        let cur_w = (src_w + (sheet_w - src_w) * morph_t) * pull_scale;
        let cur_h = (src_h + (sheet_h - src_h) * morph_t) * pull_scale;
        let base_x = src_x + (target_x - src_x) * morph_t;
        let base_y = src_y + (target_y - src_y) * morph_t;
        let cur_x = base_x + (1.0 - pull_scale) * (sheet_w * 0.5);
        let cur_y = base_y + pull_dy;

        // Rust reveal thresholds: body (t-0.74)/0.26, close (t-0.85)/0.15
        let show_body = if reduced { 1.0 } else { kui_ui::ease(kui_ui::clamp01((t - 0.74) / 0.26)) };
        let show_close = if reduced { 1.0 } else { kui_ui::ease(kui_ui::clamp01((t - 0.85) / 0.15)) };
        let backdrop_a = 0.52 * (if reduced { 1.0 } else { t }) * (1.0 - kui_ui::clampf(pull_px / 400.0, 0.0, 0.55));
        let scroll_ratio = kui_ui::clamp01(st.scroll_y / max(1.0, max_scroll));

        let p2 = kui::tr(
            ui,
            "Look from one edge of the photograph to the opposite edge. Repeated shapes connect the foreground with the details in the distance.",
            "从照片的一边看向另一边。重复的形状把近处和远处的细节连在一起。",
        );
        let pull_quote = kui::tr(
            ui,
            "Look for the places where the eye naturally pauses.",
            "留意目光自然停下的地方。",
        );
        let p3 = kui::tr(
            ui,
            "Small details help establish distance: a brighter edge can bring a nearby object forward, while softer marks let the background recede into the light.",
            "小细节有助于建立距离感。更亮的边缘让近处的物件突出，柔和的笔触让背景退入光线之中。",
        );
        let p4 = kui::tr(
            ui,
            "Return to the scene an hour later and the geometry stays identical while the mood shifts completely with the angle of the sun.",
            "一小时后再回到同一处，几何结构毫无变化，情绪却已随日光角度彻底转变。",
        );

        let body_px = kui_ui::clampf(cur_w / 16.0, 16.0, 48.0);
        let body_el = kui_ui::div(ui)
            .w_full()
            .px_pad(body_px)
            .pt(28.0)
            .pb(56.0)
            .flex_col()
            .gap(18.0)
            .opacity(show_body)
            .child(
                kui_ui::div(ui)
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .child(
                        kui_ui::div(ui)
                            .size(28.0)
                            .flex_none()
                            .rounded_full()
                            .bg(p.tray)
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .child(kui_ui::text_el(ui, "K").text_size(12.5).font_semibold().text_color(p.ink)),
                    )
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Kense Journal", "Kense 读刊"))
                            .text_size(13.0)
                            .font_medium()
                            .text_color(p.ink),
                    )
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Nov 10, 2026", "2026 年 11 月 10 日"))
                            .text_size(12.5)
                            .text_color(p.faint),
                    ),
            )
            .child(
                kui_ui::text_el(ui, item.opening)
                    .text_size(16.0)
                    .line_height(26.0)
                    .text_color(p.ink),
            )
            .child(
                kui_ui::text_el(ui, p2)
                    .text_size(16.0)
                    .line_height(26.0)
                    .text_color(p.secondary),
            )
            .child(
                kui_ui::div(ui)
                    .flex_row()
                    .gap(14.0)
                    .py_pad(2.0)
                    .child(kui_ui::div(ui).w(2.0).flex_none().bg(p.line))
                    .child(
                        kui_ui::text_el(ui, pull_quote)
                            .flex_1()
                            .min_w_0()
                            .text_size(22.0)
                            .line_height(31.0)
                            .font_medium()
                            .text_color(p.ink),
                    ),
            )
            .child(
                kui_ui::text_el(ui, p3)
                    .text_size(16.0)
                    .line_height(26.0)
                    .text_color(p.secondary),
            )
            .child(
                kui_ui::text_el(ui, p4)
                    .text_size(16.0)
                    .line_height(26.0)
                    .text_color(p.secondary),
            );

        let close_lbl = if st.close_label.len > 0 { st.close_label } else { kui::tr(ui, "Close article", "关闭文章") };
        let hero_wrap = kui_ui::div(ui)
            .id_u64(hero_eid)
            .w_full()
            .flex_none()
            .child(render_hero(ui, item, st.shown, cur_w, st.aspect, radius, true));

        let sheet = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(base, "article-sheet"))
            .role(kgpui::Role.Dialog)
            .aria_label(item.title)
            .overlay()
            .absolute()
            .left(cur_x)
            .top(cur_y)
            .w(cur_w)
            .h(cur_h)
            .rounded(radius)
            .bg(p.panel)
            .overflow_hidden()
            .flex_col()
            .child(
                kui_ui::div(ui)
                    .id_u64(reading_eid)
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .size_full()
                    .overflow_y_scroll()
                    .flex_col()
                    .child(hero_wrap)
                    .child(body_el),
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_child(base, "article-progress"))
                    .absolute()
                    .top(0.0)
                    .left(0.0)
                    .h(3.0)
                    .w(cur_w * scroll_ratio)
                    .bg(p.bright)
                    .opacity(show_body),
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(close_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(close_lbl)
                    .tab_index(0)
                    .focus_ring(kui_ui::rgb(0x171717))
                    .absolute()
                    .right(14.0)
                    .top(14.0)
                    .size(36.0)
                    .rounded_full()
                    .bg(kgpui::white().opacity(0.82))
                    .border_1()
                    .border_color(kgpui::black().opacity(0.10))
                    .hover_bg(kgpui::white())
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .opacity(show_close)
                    .child(kui::glyph_icon(ui, kui::Glyph.Close, 16.0, kgpui::black())),
            );

        // Backdrop sibling behind sheet
        wrap = wrap
            .child(
                kui_ui::div(ui)
                    .id_u64(backdrop_eid)
                    .overlay()
                    .absolute()
                    .top(0.0)
                    .left(0.0)
                    .w(ui.viewport_w)
                    .h(ui.viewport_h)
                    .bg(kgpui::black().opacity(backdrop_a)),
            )
            .child(sheet);
    }

    wrap
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:card_to_article");
    let sid2 = kui_ui::eid_hash("demo:card_to_article:drag");
    var st = new("card-to-article");
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            st.selected = (r.int_val & 15) - 1;
            st.shown = ((r.int_val >> 4) & 15) - 1;
            st.closing_scroll = ((r.int_val >> 8) & 1) != 0;
            st.movement = r.primary_slide;
            st.pull = r.secondary_slide;
            st.scroll_y = r.scroll_y;
            st.close_scroll_from = r.float_val;
            st.close_scroll_start_t = r.float_val2;
        }
    }
    {
        let r2 .= ui.state_of(sid2);
        if r2.initialized {
            st.dragging = r2.bool_val;
            st.drag_start_x = r2.float_val;
            st.drag_start_y = r2.float_val2;
            st.drag_last_y = r2.scroll_x;
            st.drag_raw = r2.scroll_y;
            st.drag_last_secs = r2.clock.start_secs;
        }
    }
    let el = st.render(ui);
    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.int_val = ((st.selected + 1) & 15)
            | (((st.shown + 1) & 15) << 4)
            | (if st.closing_scroll { 1 << 8 } else { 0 });
        r.primary_slide = st.movement;
        r.secondary_slide = st.pull;
        r.scroll_y = st.scroll_y;
        r.float_val = st.close_scroll_from;
        r.float_val2 = st.close_scroll_start_t;
    }
    {
        let r2 .= ui.state_of(sid2);
        r2.initialized = true;
        r2.bool_val = st.dragging;
        r2.float_val = st.drag_start_x;
        r2.float_val2 = st.drag_start_y;
        r2.scroll_x = st.drag_last_y;
        r2.scroll_y = st.drag_raw;
        r2.clock.start_secs = st.drag_last_secs;
    }
    el
}
