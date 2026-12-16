// ModelMenu — Frontier model picker card with gliding warm-rose selection band and soft alpha-masked edges.
// Source-to-source pure-K translation of upstream `registry/src/components/model_menu.rs`.

namespace kui_model_menu;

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
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.pro_icons;
import primitives.brand_mark;
import components.pro_chrome;

// ── Upstream Model Catalog & Helpers ─────────────────────────────────────────

struct MenuModel {
    id_str: const u8[:] = "",
    name: const u8[:] = "",
    provider: const u8[:] = "",
}

fn default_menu_model(idx: i64) -> MenuModel {
    if idx == 0 { return MenuModel { id_str: "deepseek", name: "DeepSeek", provider: "deepseek" }; }
    if idx == 1 { return MenuModel { id_str: "gpt", name: "GPT", provider: "gpt" }; }
    if idx == 2 { return MenuModel { id_str: "claude-opus", name: "Claude Opus", provider: "claude" }; }
    if idx == 3 { return MenuModel { id_str: "gemini", name: "Gemini", provider: "gemini" }; }
    if idx == 4 { return MenuModel { id_str: "mistral-large", name: "Mistral Large", provider: "mistral" }; }
    if idx == 5 { return MenuModel { id_str: "qwen", name: "Qwen", provider: "qwen" }; }
    MenuModel { id_str: "llama", name: "Llama", provider: "meta" }
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn mm_smoothstep(e0: f32, e1: f32, x: f32) -> f32 {
    let t = max(0.0, min(1.0, (x - e0) / (e1 - e0)));
    t * t * (3.0 - 2.0 * t)
}

fn scene_mask_alpha(sx: f32, sy: f32) -> f32 {
    let mx = 1.0 - mm_smoothstep(384.0 - 62.0, 384.0 - 4.0, sx);
    let my = 1.0 - mm_smoothstep(340.0 * 0.56, 340.0 * 0.95, sy);
    max(0.0, min(1.0, mx * my))
}

let MM_PLATE_W: i32 = 220;
let MM_PLATE_H: i32 = 196;
var mm_plate_tex: u8[172480] = [0; 172480];

fn mm_clamp_u8(v: f32) -> u8 {
    let c = kui_ui::clamp01(v) * 255.0 + 0.5;
    if c <= 0.0 { return 0; }
    if c >= 255.0 { return 255; }
    c as u8
}

fn mm_tl_corner_sdf(x: f32, y: f32, left: f32, top: f32, r: f32) -> f32 {
    let ax = left + r - x;
    let ay = top + r - y;
    if ax > 0.0 && ay > 0.0 {
        sqrt(ax * ax + ay * ay) - r
    } else {
        max(ax, ay) - r
    }
}

fn active_walk_index(selected: i64, walk: i64, row_count: i64, hold_ms: i64, elapsed_ms: i64) -> i64 {
    if row_count <= 0 { return 0; }
    let base = if selected >= row_count { row_count - 1 } else { selected };
    let span = if walk > row_count { row_count } else { walk };
    if span <= 1 || hold_ms <= 0 { return base; }
    let step_period = hold_ms + 520;
    let steps = elapsed_ms / step_period;
    if base < span {
        return (base + steps) % span;
    }
    (base + steps) % row_count
}

fn slide_get(s: kui_ui::Slide&, ui: kui_ui::Ui&, reduced: bool) -> f32 {
    let v, act = s.value(reduced);
    if act { ui.request_animation_frame(); }
    v
}

// Bare 18px provider SVG mark (NO nested pro_app_tile box!) + 18x18 r=4.5 monogram fallback
fn render_model_mark(ui: kui_ui::Ui&, provider: const u8[:], name: const u8[:], dark: bool) -> kui_ui::El {
    let ink = if dark { kui_ui::rgb(0xededef) } else { kui_ui::rgb(0x18181b) };
    if provider == "qwen" {
        let qwen_svg = "<path fill=\"currentColor\" d=\"M23.919 14.545 20.817 9.17l1.47-2.544a.56.56 0 0 0 0-.566l-1.633-2.83a.57.57 0 0 0-.49-.283h-6.207L12.487.402a.57.57 0 0 0-.49-.284H8.732a.56.56 0 0 0-.49.284L5.139 5.775h-2.94a.56.56 0 0 0-.49.284L.077 8.887a.56.56 0 0 0 0 .567L3.18 14.83l-1.47 2.545a.56.56 0 0 0 0 .566l1.634 2.83a.57.57 0 0 0 .49.283h6.205l1.47 2.545a.57.57 0 0 0 .49.284h3.266a.57.57 0 0 0 .49-.284l3.104-5.375h2.94a.57.57 0 0 0 .49-.283l1.634-2.828a.55.55 0 0 0-.004-.568M8.733.686l1.634 2.828-1.634 2.828H21.8L20.164 9.17H7.425L5.63 6.06Zm1.306 19.801-6.205-.002 1.634-2.83h3.265L2.201 6.344h3.267q3.182 5.517 6.367 11.032zm10.124-5.66L18.53 12l-6.532 11.315-1.634-2.83c2.129-3.673 4.25-7.351 6.373-11.028h3.592l3.102 5.374z\"/>";
        let qcol = if dark { kui_ui::rgb(0x8173f3) } else { kui_ui::rgb(0x7c6cf0) };
        return kui_ui::svg_el(ui, qwen_svg, 18.0, 24.0, qcol);
    }
    let artwork = kui::pro_app_artwork(provider);
    if artwork.len > 0 {
        return kui_ui::svg_el(ui, artwork, 18.0, 24.0, ink);
    }
    let bm, ok = kui::infer_app_brand(provider);
    if ok {
        return kui::brand_mark_el(ui, bm, 18.0, ink);
    }
    // Fallback 18x18 r=4.5 monogram badge (first ASCII letter or "M")
    var mono: u8[..2] = [];
    if name.len > 0 && name[0] >= 33 && name[0] <= 126 {
        let ch = name[0];
        mono.push(if ch >= 'a' && ch <= 'z' { ch - 32 } else { ch });
    } else {
        mono.push('M');
    }
    kui_ui::div(ui)
        .size(18.0)
        .flex_none()
        .rounded(4.5)
        .bg(if dark { kgpui::white().with_alpha(0.10) } else { kgpui::black().with_alpha(0.06) })
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, mono[..]).text_size(10.5).font_semibold().text_color(ink))
}

// ── State & Builders ─────────────────────────────────────────────────────────

struct ModelMenu {
    id_str: const u8[:] = "model-menu",
    custom_models: MenuModel[..9] = [],
    has_title: bool = true,
    title_override: const u8[:] = "",
    selected: i64 = 1, // "GPT" default
    playing: bool = true,
    hold_ms: i64 = 2200,
    walk: i64 = 3,
    loading: bool = false,
    empty: bool = false,
    hovered_row: i64 = -1,
    event_selected: bool = false,
    band_slide: kui_ui::Slide = kui_ui::Slide {},
    row_press: kui_ui::Slide[9] = [
        kui_ui::Slide {}, kui_ui::Slide {}, kui_ui::Slide {},
        kui_ui::Slide {}, kui_ui::Slide {}, kui_ui::Slide {},
        kui_ui::Slide {}, kui_ui::Slide {}, kui_ui::Slide {},
    ],
    row_was_down: bool[9] = [false, false, false, false, false, false, false, false, false],
    clock_start: f64 = 0.0,
    inited: bool = false,
}

fn new(id: const u8[:] = "model-menu") -> ModelMenu {
    var st = ModelMenu {
        id_str: id,
        selected: 1,
        playing: true,
        hold_ms: 2200,
        walk: 3,
        band_slide: kui_ui::slide_new(35.0),
        clock_start: kui_ui::now_secs(),
        inited: true,
        ..
    };
    for i in 0..9 { st.row_press[i] = kui_ui::slide_snappy(0.0); }
    st
}

fn with_models(st: ModelMenu, models: const MenuModel[:]) -> ModelMenu {
    var out = st;
    let n = min(9, models.len);
    out.custom_models.resize(n, MenuModel {});
    var i: i64 = 0;
    while i < n {
        out.custom_models[i] = models[i];
        i += 1;
    }
    if n > 0 && out.selected >= n { out.selected = 0; }
    out
}

fn with_title(st: ModelMenu, title: const u8[:]) -> ModelMenu {
    var out = st;
    out.has_title = title.len > 0;
    out.title_override = title;
    out
}

fn with_no_title(st: ModelMenu) -> ModelMenu {
    var out = st;
    out.has_title = false;
    out.title_override = "";
    out
}

fn with_selected(st: ModelMenu, idx: i64) -> ModelMenu {
    var out = st;
    var k = idx;
    if k < 0 { k = 0; }
    if k >= 9 { k = 8; }
    out.selected = k;
    out.band_slide = kui_ui::slide_new(k * 35.0);
    out
}

fn set_selected(st: ModelMenu&, idx: i64, ui: kui_ui::Ui&) {
    let rc = row_count_of(st);
    if rc <= 0 { return; }
    var k = idx;
    if k < 0 { k = 0; }
    if k >= rc { k = rc - 1; }
    st.selected = k;
    st.clock_start = kui_ui::now_secs();
    st.event_selected = true;
    st.band_slide.duration(k * 35.0, 0.42, is_reduced(ui));
    ui.request_animation_frame();
}

fn with_playing(st: ModelMenu, on: bool) -> ModelMenu {
    var out = st;
    out.playing = on;
    out
}

fn with_hold(st: ModelMenu, ms: i64) -> ModelMenu {
    var out = st;
    out.hold_ms = if ms < 200 { 200 } else { ms };
    out
}

fn with_walk(st: ModelMenu, n: i64) -> ModelMenu {
    var out = st;
    out.walk = if n < 1 { 1 } else { n };
    out
}

fn with_loading(st: ModelMenu, on: bool) -> ModelMenu {
    var out = st;
    out.loading = on;
    out
}

fn with_empty(st: ModelMenu, on: bool) -> ModelMenu {
    var out = st;
    out.empty = on;
    out
}

fn row_count_of(st: const ModelMenu&) -> i64 {
    if st.custom_models.len > 0 { return min(9, st.custom_models.len); }
    7
}

fn model_at(st: const ModelMenu&, idx: i64) -> MenuModel {
    if st.custom_models.len > 0 {
        var k = idx;
        if k < 0 { k = 0; }
        if k >= st.custom_models.len { k = st.custom_models.len - 1; }
        return st.custom_models[k];
    }
    default_menu_model(idx)
}

fn ensure_init(st: ModelMenu&, now: f64) {
    if !st.inited {
        st.selected = 1;
        st.band_slide = kui_ui::slide_new(35.0);
        for i in 0..9 { st.row_press[i] = kui_ui::slide_snappy(0.0); }
        st.clock_start = now;
        st.inited = true;
    }
}

fn render(st: ModelMenu&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let reduced = is_reduced(ui);
    let _zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let now = kui_ui::now_secs();
    ensure_init(st, now);
    st.event_selected = false;

    let base = kui_ui::eid_hash(st.id_str);
    if st.loading {
        let phase = if reduced { 0.0 } else {
            let f = (now as f32) / 1.4;
            ui.request_animation_frame();
            f - floor(f)
        };
        let sk_w = min(300.0, max(240.0, ui.viewport_w - 32.0));
        var sk_card = kui_ui::div(ui)
            .w(sk_w)
            .p(16.0)
            .rounded(12.0)
            .bg(p.card)
            .border_1()
            .border_color(p.line)
            .flex_col()
            .gap(12.0)
            .child(kui::pro_skeleton_bar_shimmer(ui, 88.0, 12.0, 6.0, phase));
        let ws: f32[5] = [148.0, 118.0, 168.0, 134.0, 156.0];
        for i in 0..5 {
            sk_card = sk_card.child(kui::pro_skeleton_bar_shimmer(ui, min(ws[i], sk_w - 40.0), 14.0, 6.0, phase));
        }
        return kui_ui::div(ui).id_u64(base).w_full().flex_row().items_center().justify_center().child(sk_card);
    }

    if st.empty {
        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .min_h(260.0)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui::pro_empty_state(
                ui,
                kui::ProIcon.Sparkles,
                kui::tr(ui, "No models available", "暂无可用模型"),
                kui::tr(ui, "Connect a provider to choose a model.", "请先连接模型提供商。"),
            ));
    }

    let row_count = row_count_of(st);
    if st.selected >= row_count { st.selected = 0; }

    // Per-row hover, press & click interactions (0.08s down / 0.14s up only on state transition!)
    var new_hov: i64 = -1;
    var any_row_focused = false;
    var idx: i64 = 0;
    while idx < row_count {
        let rid = kui_ui::eid_index(base, 20 + idx);
        if ui.is_hovered(rid) { new_hov = idx; }
        if ui.is_focused(rid) { any_row_focused = true; }
        let down_now = ui.is_pressed(rid);
        if down_now != st.row_was_down[idx] {
            st.row_was_down[idx] = down_now;
            st.row_press[idx].duration(if down_now { 1.0 } else { 0.0 }, if down_now { 0.08 } else { 0.14 }, reduced);
        }
        if ui.was_clicked(rid) {
            st.selected = idx;
            st.clock_start = now;
            st.event_selected = true;
            ui.set_focus(base, false);
        }
        idx += 1;
    }
    st.hovered_row = new_hov;

    // Focus-guarded keyboard navigation with native K key names (`Down`/`Up`/`Return`/`Space`/`j`/`k`)
    if ui.is_focused(base) || any_row_focused {
        if ui.key_pressed_named("Down") || ui.key_pressed_named("j") {
            st.selected = (st.selected + 1) % row_count;
            st.clock_start = now;
            st.event_selected = true;
        } else if ui.key_pressed_named("Up") || ui.key_pressed_named("k") {
            st.selected = (st.selected + row_count - 1) % row_count;
            st.clock_start = now;
            st.event_selected = true;
        } else if ui.key_pressed_named("Space") {
            st.playing = !st.playing;
            st.clock_start = now;
        } else if ui.key_pressed_named("Return") {
            let sel_i = st.selected % row_count;
            st.event_selected = true;
            st.row_press[sel_i].reset(1.0);
            st.row_press[sel_i].duration(0.0, 0.16, reduced);
        }
    }

    let auto_animate = st.playing && !reduced && st.hovered_row < 0;
    let elapsed_ms: i64 = if auto_animate { ((now - st.clock_start) * 1000.0) as i64 } else { 0 };
    if auto_animate { ui.request_animation_frame(); }

    let target_row: i64 = if st.hovered_row >= 0 {
        st.hovered_row
    } else if auto_animate {
        active_walk_index(st.selected, st.walk, row_count, st.hold_ms, elapsed_ms)
    } else {
        st.selected
    };

    let row_h: f32 = 35.0;
    let target_y: f32 = target_row * row_h;
    if abs(st.band_slide.to - target_y) > 0.25 {
        st.band_slide.duration(target_y, if st.hovered_row >= 0 { 0.34 } else { 0.52 }, reduced);
    }
    let band_y = if reduced { target_y } else { slide_get(st.band_slide, ui, reduced) };

    // Responsive scene scale so 320px/390px mobile fits with zero overflow
    let scene_w = min(384.0, max(280.0, ui.viewport_w - 24.0));
    let sc = scene_w / 384.0;
    let scene_h = 340.0 * sc;
    let card_left: f32 = (if scene_w < 360.0 { 16.0 } else { 40.0 }) * sc;
    let card_top: f32 = 34.0 * sc;
    let card_w: f32 = scene_w - card_left;
    let header_shift: f32 = if st.has_title { 20.0 } else { 0.0 };
    let rows_top: f32 = card_top + (12.0 + header_shift) * sc;
    let row_h_px = row_h * sc;

    // ── Smooth Anti-Aliased Alpha-Masked Plate (true transparent edge dissolve — zero grid banding!) ──
    let card_c = if dark { kui_ui::rgb(0x141416) } else { kgpui::white() };
    let bdr_c = if dark { kgpui::white().with_alpha(0.09) } else { kgpui::black().with_alpha(0.08) };
    let pick_rgb = if dark { kui_ui::rgb(0xcc5a8e) } else { kui_ui::rgb(0xe8368c) };
    let pick_line_rgb = if dark { kui_ui::rgb(0xec7cb0) } else { kui_ui::rgb(0xe22e86) };
    let pick_a0: f32 = if dark { 0.20 } else { 0.11 };
    let pick_a60: f32 = if dark { 0.065 } else { 0.035 };
    let pick_line_a: f32 = if dark { 0.28 } else { 0.20 };

    let b_top = rows_top + band_y * sc;
    let b_bot = b_top + row_h_px;
    let card_r = 10.0 * sc;
    let aa = max(1.0, max(scene_w / (MM_PLATE_W as f32), scene_h / (MM_PLATE_H as f32))) * 0.92;
    let card_rgba = kui_ui::to_rgba(card_c);
    let bdr_rgba = kui_ui::to_rgba(bdr_c);
    let pick_rgba = kui_ui::to_rgba(pick_rgb);
    let line_rgba = kui_ui::to_rgba(pick_line_rgb);
    let sh_alpha_base: f32 = if dark { 0.24 } else { 0.055 };
    let inv_sc = 1.0 / max(0.001, sc);
    let inv_card_w = 1.0 / max(1.0, card_w);

    var py: i32 = 0;
    while py < MM_PLATE_H {
        let y = (py + 0.5) * (scene_h / (MM_PLATE_H as f32));
        let sy_norm = y * inv_sc;
        let my_m = 1.0 - mm_smoothstep(340.0 * 0.56, 340.0 * 0.95, sy_norm);
        var px: i32 = 0;
        while px < MM_PLATE_W {
            let x = (px + 0.5) * (scene_w / (MM_PLATE_W as f32));
            let idx = ((py as i64) * (MM_PLATE_W as i64) + (px as i64)) * 4;
            let mx_m = 1.0 - mm_smoothstep(384.0 - 62.0, 384.0 - 4.0, x * inv_sc);
            let ma = kui_ui::clamp01(mx_m * my_m);
            if ma <= 0.002 {
                mm_plate_tex[idx] = 0;
                mm_plate_tex[idx + 1] = 0;
                mm_plate_tex[idx + 2] = 0;
                mm_plate_tex[idx + 3] = 0;
                px += 1;
                continue;
            }

            // Soft outer drop shadow on top-left corner & edge
            let sh_sd = mm_tl_corner_sdf(x + 1.5, y - 3.5, card_left, card_top, card_r);
            let sh_fall = kui_ui::clamp01(1.0 - max(0.0, sh_sd) / 7.5);
            let sa0 = sh_alpha_base * sh_fall * sh_fall;
            var pr: f32 = 0.0;
            var pg: f32 = 0.0;
            var pb_c: f32 = 0.0;
            var pa: f32 = sa0;

            // Card fill body
            let sd = mm_tl_corner_sdf(x, y, card_left, card_top, card_r);
            let body_cov = kui_ui::clamp01(0.5 - sd / aa);
            if body_cov > 0.001 {
                let inv1 = 1.0 - body_cov;
                pr = card_rgba.r * body_cov + pr * inv1;
                pg = card_rgba.g * body_cov + pg * inv1;
                pb_c = card_rgba.b * body_cov + pb_c * inv1;
                pa = body_cov + pa * inv1;

                // Gliding warm-rose highlight band & hairlines
                if y >= b_top - aa * 2.0 && y <= b_bot + aa * 2.0 && x >= card_left {
                    let u = (x - card_left) * inv_card_w;
                    let fill_a: f32 = if u <= 0.62 {
                        pick_a0 + (pick_a60 - pick_a0) * (u / 0.62)
                    } else {
                        pick_a60 * kui_ui::clamp01(1.0 - (u - 0.62) / 0.30)
                    };
                    let v_cov = kui_ui::clamp01(0.5 - max(b_top - y, y - b_bot) / aa);
                    let sa_b = fill_a * v_cov * body_cov;
                    if sa_b > 0.0005 {
                        let inv_b = 1.0 - sa_b;
                        pr = pick_rgba.r * sa_b + pr * inv_b;
                        pg = pick_rgba.g * sa_b + pg * inv_b;
                        pb_c = pick_rgba.b * sa_b + pb_c * inv_b;
                        pa = sa_b + pa * inv_b;
                    }

                    let line_fade: f32 = if u <= 0.58 {
                        1.0 - 0.25 * (u / 0.58)
                    } else {
                        0.75 * kui_ui::clamp01(1.0 - (u - 0.58) / 0.34)
                    };
                    let hl_top = kui_ui::clamp01(1.0 - abs(y - (b_top + 0.5)) / max(0.75, aa * 0.72));
                    let hl_bot = kui_ui::clamp01(1.0 - abs(y - (b_bot - 0.5)) / max(0.75, aa * 0.72));
                    let sa_l = pick_line_a * line_fade * max(hl_top, hl_bot) * body_cov;
                    if sa_l > 0.0005 {
                        let inv_l = 1.0 - sa_l;
                        pr = line_rgba.r * sa_l + pr * inv_l;
                        pg = line_rgba.g * sa_l + pg * inv_l;
                        pb_c = line_rgba.b * sa_l + pb_c * inv_l;
                        pa = sa_l + pa * inv_l;
                    }
                }

                // Crisp 1px top & left card border
                let bdr_cov = kui_ui::clamp01(1.0 - abs(sd + 0.55) / max(0.75, aa * 0.75)) * body_cov;
                let sa2 = bdr_rgba.a * bdr_cov;
                if sa2 > 0.0005 {
                    let inv2 = 1.0 - sa2;
                    pr = bdr_rgba.r * sa2 + pr * inv2;
                    pg = bdr_rgba.g * sa2 + pg * inv2;
                    pb_c = bdr_rgba.b * sa2 + pb_c * inv2;
                    pa = sa2 + pa * inv2;
                }
            }

            let out_a = pa * ma;
            if out_a <= 0.002 {
                mm_plate_tex[idx] = 0;
                mm_plate_tex[idx + 1] = 0;
                mm_plate_tex[idx + 2] = 0;
                mm_plate_tex[idx + 3] = 0;
            } else {
                let inv_pa = 1.0 / max(0.0001, pa);
                mm_plate_tex[idx] = mm_clamp_u8(pr * inv_pa);
                mm_plate_tex[idx + 1] = mm_clamp_u8(pg * inv_pa);
                mm_plate_tex[idx + 2] = mm_clamp_u8(pb_c * inv_pa);
                mm_plate_tex[idx + 3] = mm_clamp_u8(out_a);
            }
            px += 1;
        }
        py += 1;
    }

    // ── Header + Model Rows ──
    let strong_c = if dark { kgpui::white() } else { kgpui::black() };
    let ink_c = if dark { kgpui::white().with_alpha(0.92) } else { kgpui::black().with_alpha(0.88) };
    let muted_c = if dark { kgpui::white().with_alpha(0.45) } else { kgpui::black().with_alpha(0.45) };
    let faint_c = if dark { kgpui::white().with_alpha(0.40) } else { kgpui::black().with_alpha(0.36) };
    let check_ink = if dark { kui_ui::rgb(0xf4f4f5) } else { kui_ui::rgb(0x18181b) };

    let row_w = min(264.0 * sc, card_w - 16.0);
    var rows_stack = kui_ui::div(ui)
        .absolute()
        .left(card_left + 6.0 * sc)
        .top(rows_top)
        .w(row_w)
        .flex_col();

    var r_i: i64 = 0;
    while r_i < row_count {
        let model = model_at(st, r_i);
        let is_last = row_count >= 5 && r_i + 1 == row_count;
        let is_target = r_i == target_row;
        let is_checked = r_i == st.selected;
        let down = max(0.0, min(1.0, slide_get(st.row_press[r_i], ui, reduced)));
        let r_top = rows_top + r_i * row_h_px;
        let row_alpha = scene_mask_alpha((card_left + 40.0 * sc) / sc, (r_top + row_h_px * 0.5) / sc);
        let check_alpha = scene_mask_alpha((card_left + row_w - 12.0) / sc, (r_top + row_h_px * 0.5) / sc);
        let name_col = if is_last { faint_c } else if is_target || is_checked { strong_c } else { ink_c };

        let rid = kui_ui::eid_index(base, 20 + r_i);
        var row_el = kui_ui::div(ui)
            .id_u64(rid)
            .role(kgpui::Role.ListItem)
            .aria_label(model.name)
            .selected(is_checked)
            .relative()
            .w(row_w)
            .h(row_h_px)
            .pl(10.0 * sc + 2.2 * down)
            .pr(12.0 * sc + 1.5 * down)
            .top(0.6 * down)
            .rounded(8.0)
            .flex_row()
            .items_center()
            .gap(10.0 * sc)
            .cursor_pointer()
            .opacity(row_alpha)
            .child(
                kui_ui::div(ui)
                    .size(18.0)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .opacity(if is_last { 0.60 } else { 1.0 })
                    .child(render_model_mark(ui, model.provider, model.name, dark))
            )
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w(0.0)
                    .overflow_hidden()
                    .child(
                        kui_ui::text_el(ui, model.name)
                            .text_size(14.5)
                            .line_height(20.0)
                            .font_medium()
                            .text_color(name_col)
                            .whitespace_nowrap()
                            .truncate()
                    )
            );

        if is_checked {
            row_el = row_el.child(
                kui_ui::div(ui)
                    .size(14.0)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .opacity(check_alpha)
                    .child(kui::pro_icon(ui, kui::ProIcon.Check, 14.0, check_ink))
            );
        }
        rows_stack = rows_stack.child(row_el);
        r_i += 1;
    }

    let header_alpha = scene_mask_alpha((card_left + 20.0 * sc) / sc, (card_top + 20.0 * sc) / sc);
    let title_text = if st.title_override.len > 0 { st.title_override } else { kui::tr(ui, "Best models", "精选模型") };

    var scene = kui_ui::div(ui)
        .relative()
        .w(scene_w)
        .h(scene_h)
        .flex_none()
        .overflow_hidden()
        .child(kui_ui::raster_el(ui, scene_w, scene_h, MM_PLATE_W, MM_PLATE_H, mm_plate_tex).absolute().left(0.0).top(0.0));

    if st.has_title {
        scene = scene.child(
            kui_ui::div(ui)
                .absolute()
                .left(card_left + 16.0 * sc)
                .top(card_top + 11.0 * sc)
                .h(16.0)
                .flex_row()
                .items_center()
                .opacity(header_alpha)
                .child(
                    kui_ui::text_el(ui, title_text)
                        .text_size(12.0)
                        .line_height(16.0)
                        .font_medium()
                        .text_color(muted_c)
                        .whitespace_nowrap()
                )
        );
    }
    scene = scene.child(rows_stack);

    let a11y = kui::tr(
        ui,
        "Frontier model picker showing DeepSeek, GPT, Claude Opus, Gemini, Mistral Large, Qwen, and Llama",
        "包含 DeepSeek、GPT、Claude Opus、Gemini、Mistral Large、Qwen 与 Llama 的前沿模型选择菜单场景",
    );

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.ListBox)
        .aria_label(a11y)
        .tab_index(0)
        .focus_ring(p.focus)
        .rounded(14.0)
        .w_full()
        .min_h(scene_h)
        .flex_row()
        .items_center()
        .justify_center()
        .child(scene)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid0 = kui_ui::eid_hash("demo:model_menu:main");
    var st = new("model-menu");
    {
        let r0 .= ui.state_of(sid0);
        if r0.initialized {
            st.selected = r0.int_val & 15;
            st.playing = ((r0.int_val >> 4) & 1) != 0;
            st.hovered_row = ((r0.int_val >> 5) & 15) - 1;
            st.band_slide = r0.primary_slide;
            st.clock_start = r0.clock.start_secs;
        }
    }
    let menu_el = render(st, ui);
    {
        let r0 .= ui.state_of(sid0);
        r0.initialized = true;
        r0.int_val = (st.selected & 15)
            | (if st.playing { 1 << 4 } else { 0 })
            | (((st.hovered_row + 1) & 15) << 5);
        r0.primary_slide = st.band_slide;
        r0.clock.start_secs = st.clock_start;
    }

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .justify_center()
        .p(12.0)
        .child(menu_el)
}
