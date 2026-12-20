// LlmCostCalculator — Local LLM token cost estimator with persistent sliders, cache toggle,
// NaN/Inf-safe cost math, ranked proportional bars, keyboard nav, and empty/error states.
// Exact 1:1 pure-K port of KUI registry/src/components/llm_cost_calculator.rs
// and apps/story/src/extra_story/llm_cost_calculator.rs.

namespace kui_llm_cost_calculator;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.style;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.brand_mark;
import components.slider;

struct LlmModelPrice {
    id: u8[..48] = [],
    name: u8[..64] = [],
    provider: u8[..48] = [],
    input: f64 = 0.0,
    has_cached_input: bool = false,
    cached_input: f64 = 0.0,
    output: f64 = 0.0,
}

struct LlmUsage {
    input_tokens: f64 = 8000.0,
    output_tokens: f64 = 500.0,
    requests_per_day: f64 = 5000.0,
    cache_enabled: bool = false,
    cache_hit_rate: f64 = 0.0,
    days_per_month: f64 = 30.0,
}

struct LlmCost {
    valid: bool = false,
    input: f64 = 0.0,
    cached_input: f64 = 0.0,
    output: f64 = 0.0,
    total: f64 = 0.0,
    per_request: f64 = 0.0,
}

enum LlmCostEventKind {
    None,
    UsageChanged,
    Selected,
}

struct LlmCostEvent {
    kind: LlmCostEventKind = LlmCostEventKind.None,
    usage: LlmUsage = LlmUsage {},
    selected_id: u8[..48] = [],
}

struct LlmCostCalculator {
    models: LlmModelPrice[..24] = [],
    usage: LlmUsage = LlmUsage {},
    initial: LlmUsage = LlmUsage {},
    has_selected: bool = false,
    selected_id: u8[..48] = [],
    simulated: bool = false,
    sl_in: kui_slider::Slider = kui_slider::Slider { id_str: "llm-sl-in", label: "Input tokens", .. },
    sl_out: kui_slider::Slider = kui_slider::Slider { id_str: "llm-sl-out", label: "Output tokens", .. },
    sl_req: kui_slider::Slider = kui_slider::Slider { id_str: "llm-sl-req", label: "Requests per day", .. },
    sl_cache: kui_slider::Slider = kui_slider::Slider { id_str: "llm-sl-cache", label: "Cache hit rate", .. },
    sliders_ready: bool = false,
    last_event: LlmCostEvent = LlmCostEvent {},
    demo_zh: bool = false,
}

fn cpy48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    while i < min(s.len, 48) { dst.push(s[i]); i += 1; }
}
fn cpy64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    while i < min(s.len, 64) { dst.push(s[i]); i += 1; }
}

fn llm_model_price_new(id: const u8[:], name: const u8[:], provider: const u8[:], input: f64, output: f64) -> LlmModelPrice {
    var m = LlmModelPrice { input: input, has_cached_input: false, cached_input: 0.0, output: output, .. };
    cpy48(m.id, id);
    cpy64(m.name, name);
    cpy48(m.provider, provider);
    m
}

fn with_cached_input(m: LlmModelPrice, price: f64) -> LlmModelPrice {
    LlmModelPrice { has_cached_input: true, cached_input: price, ..m }
}

fn llm_usage_new(input_tokens: f64, output_tokens: f64, requests_per_day: f64) -> LlmUsage {
    LlmUsage {
        input_tokens: input_tokens,
        output_tokens: output_tokens,
        requests_per_day: requests_per_day,
        cache_enabled: false,
        cache_hit_rate: 0.0,
        days_per_month: 30.0,
    }
}

fn compute_llm_cost(model: const LlmModelPrice&, usage: LlmUsage) -> LlmCost {
    if !is_finite(model.input) || model.input < 0.0
        || !is_finite(model.output) || model.output < 0.0
        || !is_finite(usage.input_tokens) || usage.input_tokens < 0.0
        || !is_finite(usage.output_tokens) || usage.output_tokens < 0.0
        || !is_finite(usage.requests_per_day) || usage.requests_per_day < 0.0
        || !is_finite(usage.days_per_month) || usage.days_per_month < 0.0
        || !is_finite(usage.cache_hit_rate) || usage.cache_hit_rate < 0.0 || usage.cache_hit_rate > 1.0
    {
        return LlmCost { valid: false };
    }
    let cached_price = if model.has_cached_input { model.cached_input } else { model.input };
    if !is_finite(cached_price) || cached_price < 0.0 {
        return LlmCost { valid: false };
    }
    let share = if usage.cache_enabled { usage.cache_hit_rate } else { 0.0 };
    let multiplier = usage.requests_per_day * usage.days_per_month / 1000000.0;
    let input = usage.input_tokens * (1.0 - share) * model.input * multiplier;
    let cached_input = usage.input_tokens * share * cached_price * multiplier;
    let output = usage.output_tokens * model.output * multiplier;
    let per_request = (usage.input_tokens * ((1.0 - share) * model.input + share * cached_price)
        + usage.output_tokens * model.output) / 1000000.0;
    let total = input + cached_input + output;
    if !is_finite(input) || !is_finite(cached_input) || !is_finite(output)
        || !is_finite(total) || !is_finite(per_request)
    {
        return LlmCost { valid: false };
    }
    LlmCost { valid: true, input: input, cached_input: cached_input, output: output, total: total, per_request: per_request }
}

fn clamp_finite(v: f64, hi: f64) -> f64 {
    if !is_finite(v) { return 0.0; }
    min(hi, max(0.0, v))
}

fn init_sliders(st: LlmCostCalculator&) {
    st.sl_in = kui_slider::new("llm-sl-in", "Input tokens", 0.0, 200000.0, 100.0, kui_slider::SlideValue { low: clamp_finite(st.usage.input_tokens, 200000.0) });
    st.sl_out = kui_slider::new("llm-sl-out", "Output tokens", 0.0, 16000.0, 100.0, kui_slider::SlideValue { low: clamp_finite(st.usage.output_tokens, 16000.0) });
    st.sl_req = kui_slider::new("llm-sl-req", "Requests per day", 0.0, 1000000.0, 100.0, kui_slider::SlideValue { low: clamp_finite(st.usage.requests_per_day, 1000000.0) });
    st.sl_cache = kui_slider::new("llm-sl-cache", "Cache hit rate", 0.0, 100.0, 1.0, kui_slider::SlideValue { low: clamp_finite(st.usage.cache_hit_rate * 100.0, 100.0) });
    st.sliders_ready = true;
}

fn new(models: const LlmModelPrice[:], usage: LlmUsage) -> LlmCostCalculator {
    var st = LlmCostCalculator {
        usage: usage,
        initial: usage,
        simulated: false,
        ..
    };
    st.models.resize(models.len, LlmModelPrice {});
    var i: i64 = 0;
    while i < models.len { st.models[i] = models[i]; i += 1; }
    if st.models.len > 0 {
        st.has_selected = true;
        cpy48(st.selected_id, st.models[0].id);
    }
    init_sliders(st);
    st
}

fn with_simulated(st: LlmCostCalculator, simulated: bool) -> LlmCostCalculator {
    LlmCostCalculator { simulated: simulated, ..st }
}

fn set_usage(st: LlmCostCalculator&, usage: LlmUsage) {
    st.usage = usage;
    init_sliders(st);
}

fn set_models(st: LlmCostCalculator&, models: const LlmModelPrice[:]) {
    st.models.resize(models.len, LlmModelPrice {});
    var i: i64 = 0;
    while i < models.len { st.models[i] = models[i]; i += 1; }
    var kept = false;
    if st.has_selected {
        i = 0;
        while i < st.models.len {
            if st.models[i].id == st.selected_id { kept = true; break; }
            i += 1;
        }
    }
    if !kept {
        if st.models.len > 0 {
            st.has_selected = true;
            cpy48(st.selected_id, st.models[0].id);
        } else {
            st.has_selected = false;
            st.selected_id.resize(0);
        }
    }
}

fn reset(st: LlmCostCalculator&) {
    let init_u = st.initial;
    set_usage(st, init_u);
    st.last_event = LlmCostEvent { kind: LlmCostEventKind.UsageChanged, usage: init_u, .. };
}

fn select(st: LlmCostCalculator&, index: i64) {
    if index < 0 || index >= st.models.len { return; }
    if !st.has_selected || st.selected_id != st.models[index].id {
        st.has_selected = true;
        cpy48(st.selected_id, st.models[index].id);
        var ev = LlmCostEvent { kind: LlmCostEventKind.Selected, .. };
        cpy48(ev.selected_id, st.models[index].id);
        st.last_event = ev;
    }
}

fn match_brand(name: const u8[:]) -> kui::BrandMark, bool {
    var lower: u8[..64] = [];
    var i: i64 = 0;
    while i < name.len && lower.len < 64 {
        let b = name[i];
        if b >= 'A' && b <= 'Z' { lower.push(b + 32); } else { lower.push(b); }
        i += 1;
    }
    if lower == "claude" || lower == "anthropic" || (lower.len >= 7 && lower[0..7] == "claude ") { return kui::BrandMark.Claude, true; }
    if lower == "openai" || lower == "chatgpt" || lower == "gpt"
        || (lower.len >= 4 && (lower[0..4] == "gpt-" || lower[0..4] == "gpt ")) { return kui::BrandMark.OpenAi, true; }
    if lower == "gemini" || lower == "google ai" || lower == "google gemini"
        || (lower.len >= 7 && lower[0..7] == "gemini ") { return kui::BrandMark.Gemini, true; }
    if lower == "mistral" || lower == "mistral ai" || (lower.len >= 8 && lower[0..8] == "mistral ") { return kui::BrandMark.Mistral, true; }
    if lower == "deepseek" || (lower.len >= 9 && lower[0..9] == "deepseek ") { return kui::BrandMark.DeepSeek, true; }
    if lower == "meta" || (lower.len >= 6 && lower[0..6] == "llama ") { return kui::BrandMark.Meta, true; }
    if lower == "qwen" || (lower.len >= 5 && lower[0..5] == "qwen ") { return kui::BrandMark.Qwen, true; }
    if lower == "xai" || lower == "x.ai" || lower == "grok" || (lower.len >= 5 && lower[0..5] == "grok ") { return kui::BrandMark.XAi, true; }
    return kui::BrandMark.Kense, false;
}

fn model_badge(ui: kui_ui::Ui&, model: const LlmModelPrice&, side: f32, p: kui::Paint) -> kui_ui::El {
    let icon_sz = side - 8.0;
    let bm1, ok1 = match_brand(model.name);
    let bm2, ok2 = match_brand(model.provider);
    var inner = kui_ui::div(ui);
    if ok1 {
        inner = kui::brand_mark_el(ui, bm1, icon_sz, p.ink);
    } else if ok2 {
        inner = kui::brand_mark_el(ui, bm2, icon_sz, p.ink);
    } else {
        var ch: u8[..8] = [];
        let src: const u8[:] = if model.provider.len > 0 { model.provider } else { model.name };
        if src.len > 0 {
            let cp, nxt = kui_ui::utf8_next(src, 0);
            if cp >= 'a' && cp <= 'z' { ch.push((cp - 32) as u8); }
            else {
                var k: i64 = 0;
                while k < min(nxt, 8) { ch.push(src[k]); k += 1; }
            }
        } else {
            ch.push('M');
        }
        inner = kui_ui::text_el(ui, ch).text_size(11.0).font_semibold().text_color(p.secondary);
    }
    kui_ui::div(ui)
        .size(side)
        .flex_none()
        .rounded(6.0)
        .bg(p.tray)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .justify_center()
        .child(inner)
}

fn format_money(valid: bool, v: f64) -> u8[..24] {
    var out: u8[..24] = [];
    if !valid || !is_finite(v) {
        out.append("—");
        return out;
    }
    let val = max(0.0, v);
    if val >= 1000000.0 {
        let c = round((val / 1000000.0) * 100.0) as i64;
        let w = c / 100;
        let f = c % 100;
        let s = if f < 10 { str("$", w, ".0", f, "M") } else { str("$", w, ".", f, "M") };
        var i: i64 = 0;
        while i < min(s.len, 24) { out.push(s[i]); i += 1; }
        return out;
    }
    if val >= 100000.0 {
        let c = round((val / 1000.0) * 10.0) as i64;
        let w = c / 10;
        let f = c % 10;
        let s = str("$", w, ".", f, "K");
        var i: i64 = 0;
        while i < min(s.len, 24) { out.push(s[i]); i += 1; }
        return out;
    }
    let cents = round(val * 100.0) as i64;
    let whole = cents / 100;
    let frac = cents % 100;
    let wdig = str(whole);
    out.push('$');
    var i: i64 = 0;
    while i < wdig.len {
        if i > 0 && ((wdig.len - i) % 3) == 0 && out.len < 24 { out.push(','); }
        if out.len < 24 { out.push(wdig[i]); }
        i += 1;
    }
    if out.len < 24 { out.push('.'); }
    if frac < 10 {
        if out.len < 24 { out.push('0'); }
        let fs = str(frac);
        if fs.len > 0 && out.len < 24 { out.push(fs[0]); }
    } else {
        let fs = str(frac);
        i = 0;
        while i < fs.len && out.len < 24 { out.push(fs[i]); i += 1; }
    }
    out
}

fn format_per_request(v: f64) -> u8[..24] {
    var out: u8[..24] = [];
    if !is_finite(v) { out.append("—"); return out; }
    let scaled = round(max(0.0, v) * 100000.0) as i64;
    let whole = scaled / 100000;
    let frac = scaled % 100000;
    let fdig = str(frac);
    let prefix = str("$", whole, ".");
    var i: i64 = 0;
    while i < min(prefix.len, 24) { out.push(prefix[i]); i += 1; }
    var zpad = 5 - fdig.len;
    while zpad > 0 && out.len < 24 { out.push('0'); zpad -= 1; }
    i = 0;
    while i < fdig.len && out.len < 24 { out.push(fdig[i]); i += 1; }
    out
}

fn render(st: LlmCostCalculator&, ui: kui_ui::Ui&) -> kui_ui::El {
    if !st.sliders_ready { init_sliders(st); }
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let _rm = kui::disabled_motion() || ui.reduced_motion;
    let compact = ui.viewport_w < 420.0;
    let pad_px: f32 = if compact { 16.0 } else { 24.0 };
    let slider_w: f32 = min(422.0, max(200.0, ui.viewport_w - pad_px * 2.0 - 32.0));

    st.last_event = LlmCostEvent {};

    // Update persistent sliders (never recreated per frame!)
    st.sl_in.label = kui::tr(ui, "Input tokens", "输入 token");
    st.sl_in.width = slider_w;
    let el_in, ch_in = kui_slider::render(st.sl_in, ui, []);
    if ch_in {
        st.usage.input_tokens = st.sl_in.value.low;
        st.last_event = LlmCostEvent { kind: LlmCostEventKind.UsageChanged, usage: st.usage, .. };
    }

    st.sl_out.label = kui::tr(ui, "Output tokens", "输出 token");
    st.sl_out.width = slider_w;
    let el_out, ch_out = kui_slider::render(st.sl_out, ui, []);
    if ch_out {
        st.usage.output_tokens = st.sl_out.value.low;
        st.last_event = LlmCostEvent { kind: LlmCostEventKind.UsageChanged, usage: st.usage, .. };
    }

    st.sl_req.label = kui::tr(ui, "Requests per day", "每日请求");
    st.sl_req.width = slider_w;
    let el_req, ch_req = kui_slider::render(st.sl_req, ui, []);
    if ch_req {
        st.usage.requests_per_day = st.sl_req.value.low;
        st.last_event = LlmCostEvent { kind: LlmCostEventKind.UsageChanged, usage: st.usage, .. };
    }

    st.sl_cache.label = kui::tr(ui, "Cache hit rate", "缓存命中率");
    st.sl_cache.width = slider_w;
    let el_cache, ch_cache = kui_slider::render(st.sl_cache, ui, []);
    if ch_cache {
        st.usage.cache_hit_rate = st.sl_cache.value.low / 100.0;
        st.last_event = LlmCostEvent { kind: LlmCostEventKind.UsageChanged, usage: st.usage, .. };
    }

    let cache_btn_id = kui_ui::eid_hash("llm-cache");
    let reset_btn_id = kui_ui::eid_hash("llm-reset");
    let model_base = kui_ui::eid_hash("llm-cost-model");

    if ui.was_clicked(cache_btn_id) {
        st.usage.cache_enabled = !st.usage.cache_enabled;
        st.last_event = LlmCostEvent { kind: LlmCostEventKind.UsageChanged, usage: st.usage, .. };
    }
    if ui.was_clicked(reset_btn_id) {
        reset(st);
    }

    // Compute dynamic costs & ranked ordering (no cap at 8!)
    let n = st.models.len;
    var costs: LlmCost[>..] = [];
    costs.resize(n, LlmCost {});
    var ranking: i64[>..] = [];
    ranking.resize(n, 0);
    var max_total: f64 = 0.0;
    var any_invalid = false;
    var i: i64 = 0;
    while i < n {
        let c = compute_llm_cost(st.models[i], st.usage);
        costs[i] = c;
        ranking[i] = i;
        if c.valid {
            if c.total > max_total { max_total = c.total; }
        } else {
            any_invalid = true;
        }
        i += 1;
    }
    // Stable sort ascending by total cost (valid before invalid)
    i = 0;
    while i < n {
        var j = i + 1;
        while j < n {
            let ca = costs[ranking[i]];
            let cb = costs[ranking[j]];
            let swap = if ca.valid && cb.valid { cb.total < ca.total }
                else if !ca.valid && cb.valid { true }
                else if !ca.valid && !cb.valid { ranking[j] < ranking[i] }
                else { false };
            if swap {
                let tmp = ranking[i];
                ranking[i] = ranking[j];
                ranking[j] = tmp;
            }
            j += 1;
        }
        i += 1;
    }

    // Model row clicks & keyboard navigation in ranked order
    var rk: i64 = 0;
    while rk < n {
        let idx = ranking[rk];
        let rid = kui_ui::eid_index(model_base, idx);
        if ui.was_clicked(rid) {
            select(st, idx);
        }
        if ui.is_focused(rid) {
            if ui.key_pressed_named("Return") || ui.key_pressed_named("Space") {
                select(st, idx);
                break;
            } else if ui.key_pressed_named("Up") || ui.key_pressed_named("Left") {
                let prev = ranking[max(0, rk - 1)];
                select(st, prev);
                ui.set_focus(kui_ui::eid_index(model_base, prev));
                break;
            } else if ui.key_pressed_named("Down") || ui.key_pressed_named("Right") {
                let nxt = ranking[min(n - 1, rk + 1)];
                select(st, nxt);
                ui.set_focus(kui_ui::eid_index(model_base, nxt));
                break;
            } else if ui.key_pressed_named("Home") {
                let first = ranking[0];
                select(st, first);
                ui.set_focus(kui_ui::eid_index(model_base, first));
                break;
            } else if ui.key_pressed_named("End") {
                let last = ranking[n - 1];
                select(st, last);
                ui.set_focus(kui_ui::eid_index(model_base, last));
                break;
            }
        }
        rk += 1;
    }

    // Resolve selected model index
    var sel_i: i64 = -1;
    if st.has_selected {
        i = 0;
        while i < n {
            if st.models[i].id == st.selected_id { sel_i = i; break; }
            i += 1;
        }
    }
    if sel_i < 0 && n > 0 { sel_i = 0; }
    let sel_cost = if sel_i >= 0 && sel_i < n { costs[sel_i] } else { LlmCost {} };

    var sel_meta = kui_ui::div(ui).flex_row().items_center().gap(5.0);
    if sel_i >= 0 {
        let bm1, ok1 = match_brand(st.models[sel_i].name);
        let bm2, ok2 = match_brand(st.models[sel_i].provider);
        if ok1 { sel_meta = sel_meta.child(kui::brand_mark_el(ui, bm1, 14.0, p.secondary)); }
        else if ok2 { sel_meta = sel_meta.child(kui::brand_mark_el(ui, bm2, 14.0, p.secondary)); }
        sel_meta = sel_meta.child(kui_ui::text_el(ui, st.models[sel_i].name).text_size(12.0).text_color(p.secondary).whitespace_nowrap());
    } else {
        sel_meta = sel_meta.child(kui_ui::text_el(ui, kui::tr(ui, "No model selected", "未选择模型")).text_size(12.0).text_color(p.secondary));
    }

    let header = kui_ui::div(ui)
        .w_full()
        .pb(14.0)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .flex_wrap()
        .items_start()
        .justify_between()
        .gap(12.0)
        .child(
            kui_ui::div(ui).flex_1().min_w(140.0).flex_col().gap(2.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Estimated monthly cost", "每月费用估算")).text_size(15.0).font_semibold().text_color(p.ink))
                .child(kui_ui::text_el(ui, kui::tr(ui, "Prices per one million tokens", "每百万 token 的价格")).text_size(12.0).text_color(p.faint))
        )
        .child(
            kui_ui::div(ui).flex_col().items_end().gap(3.0).flex_none()
                .child(kui_ui::text_el(ui, format_money(sel_cost.valid, sel_cost.total)).text_size(26.0).line_height(28.0).font_semibold().text_color(p.ink).whitespace_nowrap())
                .child(sel_meta)
        );

    let cache_lbl = if is_finite(st.usage.cache_hit_rate) {
        let pct = round(st.usage.cache_hit_rate * 100.0) as i64;
        str(kui::tr(ui, "Cached input", "输入缓存"), " · ", pct, "%")
    } else {
        str(kui::tr(ui, "Cached input", "输入缓存"), " · —")
    };
    let reset_lbl = kui::tr(ui, "Reset", "重置");

    let controls_row = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .id_u64(cache_btn_id)
                .role(kgpui::Role.Button)
                .aria_label(cache_lbl)
                .selected(st.usage.cache_enabled)
                .tab_index(0)
                .h(34.0)
                .px_pad(12.0)
                .rounded(rad)
                .bg(if st.usage.cache_enabled { p.bright } else { p.panel })
                .hover_bg(if st.usage.cache_enabled { kui::primary_hover(p, 0.12) } else { p.tray })
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_none()
                .child(kui_ui::text_el(ui, cache_lbl).text_size(14.0).font_medium().text_color(if st.usage.cache_enabled { p.inverse } else { p.ink }).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui)
                .id_u64(reset_btn_id)
                .role(kgpui::Role.Button)
                .aria_label(reset_lbl)
                .tab_index(0)
                .h(34.0)
                .px_pad(12.0)
                .rounded(rad)
                .bg(p.panel)
                .hover_bg(p.tray)
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_none()
                .child(kui_ui::text_el(ui, reset_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
        );

    // Models list (with empty state)
    var list = kui_ui::div(ui)
        .id("llm-cost-models")
        .role(kgpui::Role.List)
        .w_full()
        .flex_col()
        .gap(4.0)
        .pt(14.0)
        .border_t_1()
        .border_color(p.line);

    if n == 0 {
        list = list.child(
            kui_ui::div(ui).py_pad(8.0).child(
                kui_ui::text_el(ui, kui::tr(ui, "No prices provided", "尚未提供价格")).text_size(12.0).text_color(p.secondary)
            )
        );
    }

    let name_w: f32 = if compact { 96.0 } else { 138.0 };
    rk = 0;
    while rk < n {
        let idx = ranking[rk];
        let c = costs[idx];
        let is_sel = idx == sel_i;
        let rid = kui_ui::eid_index(model_base, idx);
        let hot = ui.is_hovered(rid);
        let amt = format_money(c.valid, c.total);
        let share: f32 = if max_total > 0.0 && c.valid {
            max(0.03, min(1.0, (c.total / max_total) as f32))
        } else { 0.0 };
        let bar_col = if is_sel { p.bright } else if hot { p.ink.opacity(0.36) } else { p.ink.opacity(0.22) };
        let row_bg = if is_sel { p.tray } else if hot { p.ink.opacity(0.035) } else { kgpui::transparent_black() };
        let row_border = if is_sel { p.line.blend(p.bright.opacity(0.42)) } else { kgpui::transparent_black() };
        let row_aria = str(st.models[idx].name, " · ", st.models[idx].provider, " · ", kui::tr(ui, "Rank", "排名"), " ", rk + 1, " · ", amt);

        var name_el = kui_ui::text_el(ui, st.models[idx].name).w_full().text_size(13.5).text_color(p.ink).truncate();
        if is_sel { name_el = name_el.font_semibold(); } else { name_el = name_el.font_medium(); }

        var amt_el = kui_ui::text_el(ui, amt).text_size(14.0).text_color(if is_sel { p.ink } else { p.secondary }).whitespace_nowrap();
        if is_sel { amt_el = amt_el.font_semibold(); } else { amt_el = amt_el.font_medium(); }

        var bar_track = kui_ui::div(ui).flex_1().min_w(24.0).h(6.0).rounded(3.0).bg(p.ink.opacity(0.07)).overflow_hidden();
        if share > 0.0 {
            bar_track = bar_track.child(kui_ui::div(ui).h_full().w_pct(share).rounded(3.0).bg(bar_col));
        }

        list = list.child(
            kui_ui::div(ui)
                .id_u64(rid)
                .role(kgpui::Role.Button)
                .aria_label(row_aria)
                .selected(is_sel)
                .tab_index(0)
                .w_full()
                .h(46.0)
                .px_pad(10.0)
                .rounded(rad)
                .bg(row_bg)
                .border_1()
                .border_color(row_border)
                .when(!is_sel) { it.hover_bg(p.ink.opacity(0.04)) }
                .flex_row()
                .items_center()
                .gap(10.0)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::div(ui).w(14.0).flex_row().justify_center().flex_none().child(kui_ui::text_el(ui, str(rk + 1)).text_size(12.0).text_color(p.faint).whitespace_nowrap()))
                .child(model_badge(ui, st.models[idx], 24.0, p))
                .child(kui_ui::div(ui).w(name_w).min_w(0.0).flex_none().child(name_el))
                .child(bar_track)
                .child(kui_ui::div(ui).w(78.0).flex_row().justify_end().flex_none().child(amt_el))
        );
        rk += 1;
    }

    var panel = kui_ui::div(ui)
        .id("llm-cost-panel")
        .role(kgpui::Role.Group)
        .w_full()
        .max_w(470.0)
        .p(pad_px)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(18.0)
        .child(header)
        .child(
            kui_ui::div(ui).w_full().flex_col().gap(14.0)
                .child(el_in).child(el_out).child(el_req).child(el_cache)
        )
        .child(controls_row)
        .child(list);

    if any_invalid {
        panel = panel.child(
            kui_ui::div(ui).id("llm-cost-error").role(kgpui::Role.Alert).child(
                kui_ui::text_el(
                    ui,
                    kui::tr(
                        ui,
                        "Invalid price or usage; enter finite non-negative values and a cache rate between 0 and 1.",
                        "价格或用量无效；请输入有限的非负数和 0 到 1 之间的缓存比例。",
                    ),
                ).text_size(12.0).text_color(p.danger)
            )
        );
    }

    if sel_cost.valid {
        let breakdown = kui_ui::div(ui)
            .w_full()
            .p(12.0)
            .rounded(rad)
            .bg(p.tray)
            .border_1()
            .border_color(p.line)
            .flex_col()
            .gap(6.0)
            .child(
                kui_ui::div(ui).w_full().flex_row().items_center().justify_between()
                    .child(kui_ui::text_el(ui, kui::tr(ui, "Input tokens", "输入费用")).text_size(12.5).text_color(p.secondary))
                    .child(kui_ui::text_el(ui, format_money(true, sel_cost.input)).text_size(12.5).font_medium().text_color(p.ink).whitespace_nowrap())
            )
            .child(
                kui_ui::div(ui).w_full().flex_row().items_center().justify_between()
                    .child(kui_ui::text_el(ui, kui::tr(ui, "Cached input", "缓存输入")).text_size(12.5).text_color(p.secondary))
                    .child(kui_ui::text_el(ui, format_money(true, sel_cost.cached_input)).text_size(12.5).font_medium().text_color(p.ink).whitespace_nowrap())
            )
            .child(
                kui_ui::div(ui).w_full().flex_row().items_center().justify_between()
                    .child(kui_ui::text_el(ui, kui::tr(ui, "Output tokens", "输出费用")).text_size(12.5).text_color(p.secondary))
                    .child(kui_ui::text_el(ui, format_money(true, sel_cost.output)).text_size(12.5).font_medium().text_color(p.ink).whitespace_nowrap())
            )
            .child(
                kui_ui::div(ui).w_full().pt(6.0).mt(2.0).border_t_1().border_color(p.line)
                    .flex_row().items_center().justify_between()
                    .child(kui_ui::text_el(ui, kui::tr(ui, "Cost per request", "每次请求成本")).text_size(12.5).text_color(p.secondary))
                    .child(kui_ui::text_el(ui, format_per_request(sel_cost.per_request)).text_size(12.5).font_medium().text_color(p.ink).whitespace_nowrap())
            );
        panel = panel.child(breakdown);
    }

    if st.simulated {
        panel = panel.child(
            kui_ui::text_el(ui, kui::tr(ui, "Sample rates for illustration", "示例费率仅供参考")).text_size(12.0).text_color(p.secondary)
        );
    }

    panel
}

var preview_states: LlmCostCalculator[24] = [LlmCostCalculator { .. }; 24];

fn build_demo_calc(is_zh: bool) -> LlmCostCalculator {
    var models: LlmModelPrice[>..] = [];
    models.push(llm_model_price_new("claude", "Claude Sonnet 5.5", "Anthropic", 1.2, 4.8).with_cached_input(0.25));
    models.push(llm_model_price_new("gpt", "GPT-6.1 Sol", "OpenAI", 0.5, 3.0).with_cached_input(0.15));
    models.push(llm_model_price_new("gemini", "Gemini 4 Argon", "Google AI", 2.5, 7.0));
    let usage = LlmUsage {
        input_tokens: 8000.0,
        output_tokens: 500.0,
        requests_per_day: 5000.0,
        cache_enabled: true,
        cache_hit_rate: 0.6,
        days_per_month: 30.0,
    };
    var st = new(models, usage).with_simulated(true);
    st.demo_zh = is_zh;
    st
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let g_demo .= preview_states[ui.preview_slot];
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    if kui_ui::begin_demo(ui, "demo:llm_cost_calculator:session") || g_demo.demo_zh != is_zh {
        g_demo = build_demo_calc(is_zh);
    }
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let panel = render(g_demo, ui);
    kui_ui::div(ui)
        .w_full()
        .p(if ui.viewport_w < 540.0 { 8.0 } else { 16.0 })
        .bg(p.stage)
        .rounded(rad)
        .flex_col()
        .items_center()
        .child(panel)
}
