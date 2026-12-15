// ModelCard (ModelSheet) — Inspect a model's capabilities, compare specs, and estimate monthly spend.
// Exact 1:1 pure-K port of upstream KUI `registry/src/components/model_card.rs`
// and `apps/story/src/family_story/operations.rs` ("model-card").

namespace kui_model_card;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.brand_mark;
import primitives.ops_surface;

struct Model {
    name: const u8[:] = "",
    provider: const u8[:] = "",
    description: const u8[:] = "",
    features: (const u8[:])[6] = ["", "", "", "", "", ""],
    feature_count: i64 = 0,
    context: i64 = 0,
    max_output: i64 = 0,
    input_rate: f32 = 0.0,
    output_rate: f32 = 0.0,
    score_labels: (const u8[:])[4] = ["", "", "", ""],
    score_values: f32[4] = [0.0, 0.0, 0.0, 0.0],
    score_count: i64 = 0,
}

struct ModelChanged {
    index: i64 = -1,
}

struct ModelSheet {
    id_str: const u8[:] = "model-card",
    models: Model[..16] = [],
    selected: i64 = 0,
    comparison: i64 = -1,
    volume: i64 = 100,
    dragging: bool = false,
    price: kui_ui::Slide = kui_ui::Slide {},
    price_init: bool = false,
    last_changed: i64 = -1,
}

fn new(id: const u8[:] = "model-card") -> ModelSheet {
    ModelSheet {
        id_str: id,
        models: [],
        selected: 0,
        comparison: -1,
        volume: 100,
        dragging: false,
        price: kui_ui::slide_new(0.0),
        price_init: false,
        last_changed: -1,
    }
}

fn with_models(st: ModelSheet, list: const Model[:]) -> ModelSheet {
    var out = st;
    let n = min(16, list.len);
    out.models.resize(n, Model {});
    var i: i64 = 0;
    while i < n {
        out.models[i] = list[i];
        i += 1;
    }
    if n > 0 {
        out.price = kui_ui::slide_new(out.models[0].input_rate);
        out.price_init = true;
    }
    out
}

fn choose(st: ModelSheet&, ui: kui_ui::Ui&, idx: i64) -> bool {
    if idx < 0 || idx >= st.models.len || idx == st.selected {
        return false;
    }
    let rm = kui::disabled_motion() || ui.reduced_motion;
    st.selected = idx;
    st.comparison = -1;
    if !st.price_init {
        st.price_init = true;
        st.price.reset(st.models[idx].input_rate);
    } else {
        st.price.set(st.models[idx].input_rate, rm);
    }
    st.last_changed = idx;
    ui.request_animation_frame();
    true
}

fn int_to_str(v: i64) -> u8[..24] {
    var b: u8[..24] = [];
    format(b, v);
    b
}

fn format_tokens(count: i64) -> u8[..32] {
    let raw = int_to_str(max(0, count));
    var out: u8[..32] = [];
    let n = raw.len;
    var i: i64 = 0;
    while i < n {
        if i > 0 && ((n - i) % 3) == 0 {
            out.append(",");
        }
        out.push(raw[i]);
        i += 1;
    }
    out
}

fn format_dollars(amount: f64) -> u8[..32] {
    let safe = if amount < 0.0 { 0.0 } else { amount };
    let cents = floor(safe * 100.0 + 0.5) as i64;
    let whole = cents / 100;
    let frac = cents % 100;
    let w_str = format_tokens(whole);
    var out: u8[..32] = [];
    out.append("$");
    out.append(w_str);
    out.append(".");
    if frac < 10 { out.append("0"); }
    out.append(int_to_str(frac));
    out
}

fn lower_ascii(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn has_substr_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    var i: i64 = 0;
    while i <= hay.len - needle.len {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if lower_ascii(hay[i + j]) != lower_ascii(needle[j]) {
                ok = false;
                break;
            }
            j += 1;
        }
        if ok { return true; }
        i += 1;
    }
    false
}

fn lookup_brand(name: const u8[:]) -> kui::BrandMark, bool {
    if has_substr_ci(name, "claude") || has_substr_ci(name, "anthropic") { return kui::BrandMark.Claude, true; }
    if has_substr_ci(name, "gpt") || has_substr_ci(name, "openai") { return kui::BrandMark.OpenAi, true; }
    if has_substr_ci(name, "gemini") || has_substr_ci(name, "google") { return kui::BrandMark.Gemini, true; }
    if has_substr_ci(name, "mistral") { return kui::BrandMark.Mistral, true; }
    if has_substr_ci(name, "deepseek") { return kui::BrandMark.DeepSeek, true; }
    if has_substr_ci(name, "llama") || has_substr_ci(name, "meta") { return kui::BrandMark.Meta, true; }
    if has_substr_ci(name, "qwen") { return kui::BrandMark.Qwen, true; }
    if has_substr_ci(name, "grok") || has_substr_ci(name, "xai") { return kui::BrandMark.XAi, true; }
    if has_substr_ci(name, "kense") { return kui::BrandMark.Kense, true; }
    return kui::BrandMark.Kense, false;
}

fn utf8_initials(name: const u8[:]) -> u8[..16] {
    var out: u8[..16] = [];
    var words: i64 = 0;
    var in_word = false;
    var off: i64 = 0;
    while off < name.len && words < 2 {
        let cp, nxt = kui_ui::utf8_next(name, off);
        let is_sp = cp == 32 || cp == 9 || cp == 10 || cp == 13;
        if is_sp {
            in_word = false;
        } else if !in_word {
            in_word = true;
            words += 1;
            let span = nxt - off;
            if out.len + span <= 16 {
                out.append(name[off..nxt]);
            }
        }
        if nxt <= off { off += 1; } else { off = nxt; }
    }
    out
}

fn ops_avatar_el(ui: kui_ui::Ui&, name: const u8[:], idx: i64) -> kui_ui::El {
    let p = kui::paint_get();
    let hues: u32[5] = [0x8a65ac, 0x327982, 0xab6b49, 0x5f71a1, 0x997536];
    let hue = hues[max(0, idx) % 5];
    kui_ui::div(ui)
        .size(28.0)
        .flex_none()
        .rounded_full()
        .bg(kui_ui::rgb(hue).opacity(0.18))
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, utf8_initials(name)).text_size(10.0).text_color(p.ink).whitespace_nowrap())
}

fn ops_badge_el(ui: kui_ui::Ui&, text: const u8[:]) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    kui_ui::div(ui)
        .flex_none()
        .px_pad(6.0)
        .py_pad(2.0)
        .rounded(r)
        .bg(p.stage)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, text).text_size(11.0).text_color(p.ink).whitespace_nowrap())
}

fn ops_bar_el(ui: kui_ui::Ui&, frac: f32, col: kgpui::Hsla) -> kui_ui::El {
    let p = kui::paint_get();
    kui_ui::div(ui)
        .w_full()
        .h(5.0)
        .rounded_full()
        .overflow_hidden()
        .bg(p.stage)
        .child(
            kui_ui::div(ui)
                .h_full()
                .w_pct(kui_ui::clamp01(frac))
                .rounded_full()
                .bg(col)
        )
}

fn default_demo_models(ui: const kui_ui::Ui&) -> Model[4] {
    let desc = kui::tr(
        ui,
        "Illustrative model profile for reasoning, code, and document tasks. Prices and scores are sample data.",
        "面向推理、代码和文档任务的演示档案。价格和评分均为样例数据。",
    );
    let f0 = kui::tr(ui, "Text", "文本");
    let f1 = kui::tr(ui, "Image", "图像");
    let f2 = kui::tr(ui, "Tools", "工具");
    let s0 = kui::tr(ui, "Code", "代码");
    let s1 = kui::tr(ui, "Reasoning", "推理");
    [
        Model {
            name: "Claude Opus 5.5", provider: "Anthropic", description: desc,
            features: [f0, f1, f2, "", "", ""], feature_count: 3,
            context: 1000000, max_output: 128000, input_rate: 5.0, output_rate: 25.0,
            score_labels: [s0, s1, "", ""], score_values: [0.91, 0.85, 0.0, 0.0], score_count: 2,
        },
        Model {
            name: "Claude Sonnet 5.5", provider: "Anthropic", description: desc,
            features: [f0, f1, f2, "", "", ""], feature_count: 3,
            context: 1000000, max_output: 64000, input_rate: 1.5, output_rate: 6.0,
            score_labels: [s0, s1, "", ""], score_values: [0.84, 0.78, 0.0, 0.0], score_count: 2,
        },
        Model {
            name: "GPT-6.1 Sol", provider: "OpenAI", description: desc,
            features: [f0, f1, f2, "", "", ""], feature_count: 3,
            context: 1000000, max_output: 128000, input_rate: 4.0, output_rate: 18.0,
            score_labels: [s0, s1, "", ""], score_values: [0.73, 0.67, 0.0, 0.0], score_count: 2,
        },
        Model {
            name: "Gemini 4 Argon", provider: "Google AI", description: desc,
            features: [f0, f1, f2, "", "", ""], feature_count: 3,
            context: 1000000, max_output: 64000, input_rate: 2.0, output_rate: 12.0,
            score_labels: [s0, s1, "", ""], score_values: [0.71, 0.65, 0.0, 0.0], score_count: 2,
        },
    ]
}

fn scrub_volume(st: ModelSheet&, x: f32, track_b: kui_ui::Bounds) {
    if track_b.size.width > 1.0 {
        let frac = kui_ui::clamp01((x - track_b.origin.x) / track_b.size.width);
        st.volume = max(1, min(1000, round(1.0 + 999.0 * frac) as i64));
    }
}

fn render(st: ModelSheet&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let radius = kui::theme_global().tokens.radius.md;
    let base = kui_ui::eid_hash(st.id_str);
    st.last_changed = -1;

    var card = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(522.0)
        .p(16.0)
        .rounded(radius)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(12.0);

    let count = st.models.len;
    if count == 0 {
        return card.child(kui::ops_note(ui, kui::tr(ui, "No models", "暂无模型")));
    }
    if st.selected < 0 || st.selected >= count { st.selected = 0; }

    let model_ns = kui_ui::eid_child(base, "model");
    let rival_ns = kui_ui::eid_child(base, "rival");
    let cmp_id = kui_ui::eid_child(base, "compare");
    let vol_id = kui_ui::eid_child(base, "volume");
    let track_id = kui_ui::eid_child(base, "volume-track");

    // 1. Model & rival selector clicks
    var mi: i64 = 0;
    while mi < count {
        let mid = kui_ui::eid_index(model_ns, mi);
        if ui.was_clicked(mid) {
            let _ = st.choose(ui, mi);
        }
        let rid = kui_ui::eid_index(rival_ns, mi);
        if ui.was_clicked(rid) && mi != st.selected {
            st.comparison = mi;
        }
        mi += 1;
    }

    if count > 1 && ui.was_clicked(cmp_id) {
        if st.comparison >= 0 {
            st.comparison = -1;
        } else {
            st.comparison = (st.selected + 1) % count;
        }
    }

    // 2. Volume slider drag capture & keyboard control (Left/Down -5, Right/Up +5, Home 1, End 1000)
    let vol_b = ui.bounds_of(vol_id);
    let raw_track_b = ui.bounds_of(track_id);
    let track_b = if raw_track_b.size.width > 1.0 {
        raw_track_b
    } else if vol_b.size.width > 12.0 {
        kui_ui::bounds(vol_b.origin.x + 6.0, vol_b.origin.y, vol_b.size.width - 12.0, vol_b.size.height)
    } else {
        vol_b
    };

    var ei: i64 = 0;
    while ei < ui.events.len {
        let item = ui.events[ei];
        if item.kind == kui_ui::UiEventKind.MouseDown && item.button == 1 && vol_b.size.width > 0.5 && vol_b.contains(kui_ui::point(item.x, item.y)) {
            st.dragging = true;
            scrub_volume(st, item.x, track_b);
            ui.set_focus(vol_id, false);
        } else if item.kind == kui_ui::UiEventKind.MouseMove && st.dragging && ui.mouse_down_left {
            scrub_volume(st, item.x, track_b);
        } else if item.kind == kui_ui::UiEventKind.MouseUp && item.button == 1 && st.dragging {
            st.dragging = false;
        }
        ei += 1;
    }
    if st.dragging {
        if !ui.mouse_down_left {
            st.dragging = false;
        } else {
            scrub_volume(st, ui.mouse_pos.x, track_b);
        }
    }

    if ui.is_focused(vol_id) {
        if ui.key_pressed_named("Left") || ui.key_pressed_named("Down") {
            st.volume = max(1, st.volume - 5);
        } else if ui.key_pressed_named("Right") || ui.key_pressed_named("Up") {
            st.volume = min(1000, st.volume + 5);
        } else if ui.key_pressed_named("Home") {
            st.volume = 1;
        } else if ui.key_pressed_named("End") {
            st.volume = 1000;
        }
    }

    let m = st.models[st.selected];
    if !st.price_init {
        st.price_init = true;
        st.price.reset(m.input_rate);
    }
    let disp_in_rate, pr_anim = st.price.value(rm);
    if pr_anim { ui.request_animation_frame(); }

    // 3. Selector pills row (ops_surface::btn: h(32) px(9) gap(8) borderless Clear / Primary)
    var tabs = kui_ui::div(ui).w_full().flex_row().flex_wrap().items_center().gap(8.0);
    var ti: i64 = 0;
    while ti < count {
        let mid = kui_ui::eid_index(model_ns, ti);
        let act = st.selected == ti;
        tabs = tabs.child(kui::ops_text_action(ui, mid, st.models[ti].name, act));
        ti += 1;
    }

    // 4. Brand mark (m.name -> m.provider -> tinted avatar fallback)
    let bm1, has_bm1 = lookup_brand(m.name);
    let bm2, has_bm2 = lookup_brand(m.provider);
    let mark_el = if has_bm1 {
        kui::brand_mark_el(ui, bm1, 23.0, p.ink)
    } else if has_bm2 {
        kui::brand_mark_el(ui, bm2, 23.0, p.ink)
    } else {
        ops_avatar_el(ui, m.name, st.selected)
    };

    let cmp_active = st.comparison >= 0 && st.comparison < count && st.comparison != st.selected;
    let name_swap = kui::ops_swap_label(ui, kui_ui::eid_child(base, "model-name"), m.name, 14.0, p.ink, 20.0, true);
    var header_row = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(mark_el)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w(0.0)
                .flex_col()
                .gap(0.0)
                .child(name_swap.font_semibold())
                .child(kui::ops_note(ui, m.provider).truncate())
        );
    if count > 1 {
        header_row = header_row.child(kui::ops_text_action(ui, cmp_id, kui::tr(ui, "Compare", "比较"), cmp_active));
    }

    var features = kui_ui::div(ui).w_full().flex_row().flex_wrap().items_center().gap(8.0);
    var fi: i64 = 0;
    while fi < m.feature_count && fi < 6 {
        features = features.child(ops_badge_el(ui, m.features[fi]));
        fi += 1;
    }

    card = card
        .child(tabs)
        .child(header_row)
        .child(kui::ops_note(ui, m.description))
        .child(features)
        .child(kui::ops_divider(ui));

    if cmp_active {
        let other = st.models[st.comparison];
        let col_w = min(124.0, max(74.0, (ui.viewport_w - 148.0) * 0.5));
        var rival_row = kui_ui::div(ui).w_full().flex_row().flex_wrap().items_center().gap(8.0);
        var rj: i64 = 0;
        while rj < count {
            if rj != st.selected {
                let rid = kui_ui::eid_index(rival_ns, rj);
                rival_row = rival_row.child(kui::ops_text_action(ui, rid, st.models[rj].name, st.comparison == rj));
            }
            rj += 1;
        }

        let cmp_head = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .items_center()
            .gap(8.0)
            .child(kui_ui::div(ui).flex_1().min_w(0.0))
            .child(kui_ui::div(ui).w(col_w).flex_none().flex_row().justify_end().child(kui::ops_title(ui, m.name).truncate()))
            .child(kui_ui::div(ui).w(col_w).flex_none().flex_row().justify_end().child(kui::ops_title(ui, other.name).truncate()));

        let rows_lbl: const u8[:][4] = [
            kui::tr(ui, "Context", "上下文"),
            kui::tr(ui, "Max output", "输出上限"),
            kui::tr(ui, "Input / 1M", "每百万输入"),
            kui::tr(ui, "Output / 1M", "每百万输出"),
        ];
        card = card.child(rival_row).child(cmp_head);
        var ri: i64 = 0;
        while ri < 4 {
            let va: u8[..32] = match ri {
                0 => format_tokens(m.context),
                1 => format_tokens(m.max_output),
                2 => format_dollars(m.input_rate),
                _ => format_dollars(m.output_rate),
            };
            let vb: u8[..32] = match ri {
                0 => format_tokens(other.context),
                1 => format_tokens(other.max_output),
                2 => format_dollars(other.input_rate),
                _ => format_dollars(other.output_rate),
            };
            card = card.child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .child(kui_ui::div(ui).flex_1().min_w(0.0).child(kui_ui::text_el(ui, rows_lbl[ri]).text_size(14.0).text_color(p.ink)))
                    .child(kui_ui::div(ui).w(col_w).flex_none().flex_row().justify_end().child(ops_badge_el(ui, va)))
                    .child(kui_ui::div(ui).w(col_w).flex_none().flex_row().justify_end().child(ops_badge_el(ui, vb)))
            );
            ri += 1;
        }
    } else {
        let ctx_anim = kui::ops_transition(ui, kui_ui::eid_child(base, "context-size"), m.context, 0.24);
        let out_anim = kui::ops_transition(ui, kui_ui::eid_child(base, "output-limit"), m.max_output, 0.24);
        let ctx_val = max(0, round(ctx_anim) as i64);
        let out_val = max(0, round(out_anim) as i64);

        var price_buf: u8[..96] = [];
        price_buf.append(kui::tr(ui, "Input / output per million", "每百万输入 / 输出"));
        price_buf.append(" · ");
        price_buf.append(format_dollars(disp_in_rate));
        price_buf.append(" / ");
        price_buf.append(format_dollars(m.output_rate));

        var vol_buf: u8[..24] = [];
        vol_buf.append(int_to_str(st.volume));
        vol_buf.append("M");

        let vol_frac = kui_ui::clamp01((st.volume - 1) / 999.0);
        let est_cost: f64 = st.volume * (m.input_rate * 0.8 + m.output_rate * 0.2);

        // Measured inner track width so thumb never overflows on narrow viewports!
        let card_est_w = min(522.0, max(200.0, ui.viewport_w - 24.0)) - 44.0;
        let thumb_track_w = if track_b.size.width > 1.0 { track_b.size.width } else { card_est_w };
        let thumb_x = vol_frac * thumb_track_w - 6.0;

        card = card
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .flex_wrap()
                    .gap(8.0)
                    .child(
                        kui_ui::div(ui).flex_1().min_w(120.0).flex_col().gap(8.0)
                            .child(kui::ops_note(ui, kui::tr(ui, "Context window", "上下文窗口")))
                            .child(kui::ops_title(ui, format_tokens(ctx_val)))
                    )
                    .child(
                        kui_ui::div(ui).flex_1().min_w(120.0).flex_col().gap(8.0)
                            .child(kui::ops_note(ui, kui::tr(ui, "Max output", "输出上限")))
                            .child(kui::ops_title(ui, format_tokens(out_val)))
                    )
            )
            .child(kui::ops_note(ui, price_buf))
            .child(
                kui_ui::div(ui).w_full().flex_row().items_center().justify_between().gap(8.0)
                    .child(kui::ops_note(ui, kui::tr(ui, "Monthly volume", "每月用量")))
                    .child(kui::ops_title(ui, vol_buf))
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(vol_id)
                    .role(kgpui::Role.Slider)
                    .aria_label(kui::tr(ui, "Monthly volume", "每月用量"))
                    .aria_numeric_value(st.volume)
                    .aria_min_numeric_value(1.0)
                    .aria_max_numeric_value(1000.0)
                    .aria_numeric_value_step(5.0)
                    .tab_index(0)
                    .w_full()
                    .h(26.0)
                    .px_pad(6.0)
                    .flex_row()
                    .items_center()
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .child(
                        kui_ui::div(ui)
                            .id_u64(track_id)
                            .relative()
                            .w_full()
                            .h(4.0)
                            .rounded(radius)
                            .bg(p.stage)
                            .child(kui_ui::div(ui).h_full().w_pct(vol_frac).rounded(radius).bg(p.ink))
                            .child(
                                kui_ui::div(ui)
                                    .absolute()
                                    .top(-4.0)
                                    .left(thumb_x)
                                    .size(12.0)
                                    .rounded_full()
                                    .bg(p.ink)
                            )
                    )
            )
            .child(
                kui_ui::div(ui).w_full().flex_row().items_center().justify_between().gap(8.0)
                    .child(kui::ops_note(ui, kui::tr(ui, "Estimated monthly cost", "预估月费用")))
                    .child(kui::ops_title(ui, format_dollars(est_cost)))
            );

        let bench_ns = kui_ui::eid_child(base, "benchmark");
        var si: i64 = 0;
        while si < m.score_count && si < 4 {
            let aval = kui::ops_transition(ui, kui_ui::eid_index(bench_ns, si), m.score_values[si], 0.26);
            var slbl: u8[..48] = [];
            slbl.append(m.score_labels[si]);
            slbl.append(" · ");
            slbl.append(int_to_str(round(aval * 100.0) as i64));
            slbl.append("%");
            card = card.child(
                kui_ui::div(ui).w_full().flex_col().gap(2.0)
                    .child(kui::ops_note(ui, slbl))
                    .child(ops_bar_el(ui, aval, p.success))
            );
            si += 1;
        }
    }

    card
}

// --- Session-Isolated Preview Demo (previews[16] + begin_demo) ---

var demo_previews: ModelSheet[16] = [ModelSheet {}; 16];

let DEMO_KEYS: (const u8[:])[16] = [
    "demo:model-card:0", "demo:model-card:1", "demo:model-card:2", "demo:model-card:3",
    "demo:model-card:4", "demo:model-card:5", "demo:model-card:6", "demo:model-card:7",
    "demo:model-card:8", "demo:model-card:9", "demo:model-card:10", "demo:model-card:11",
    "demo:model-card:12", "demo:model-card:13", "demo:model-card:14", "demo:model-card:15",
];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let st .= demo_previews[slot];
    let defaults = default_demo_models(ui);
    if ui.begin_demo(DEMO_KEYS[slot]) {
        st = new("model-card");
        st.models.resize(4, Model {});
        st.models[0] = defaults[0];
        st.models[1] = defaults[1];
        st.models[2] = defaults[2];
        st.models[3] = defaults[3];
        st.price = kui_ui::slide_new(st.models[0].input_rate);
        st.price_init = true;
    } else {
        // Keep localized strings in sync when language toggles without losing selection/volume
        var i: i64 = 0;
        while i < st.models.len && i < 4 {
            st.models[i].description = defaults[i].description;
            st.models[i].features = defaults[i].features;
            st.models[i].score_labels = defaults[i].score_labels;
            i += 1;
        }
    }
    st.render(ui)
}
