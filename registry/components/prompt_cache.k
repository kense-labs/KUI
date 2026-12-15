// PromptCache — Host-supplied prompt-cache outcomes with explicit, retryable requests,
// prefix segment breakdown, TTL countdown bar, cost & TTFT telemetry, and optional replay controls.
// Exact 1:1 pure-K port of KUI registry/src/components/prompt_cache.rs
// and apps/story/src/extra_story/prompt_cache.rs.

namespace kui_prompt_cache;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.brand_mark;

struct CacheSegment {
    id: u8[..48] = [],
    label: u8[..64] = [],
    tokens: i64 = 0,
    color: kgpui::Hsla = kgpui::Hsla { .. },
}

enum CacheOutcome {
    Write,
    Hit,
    Partial,
    Miss,
}

struct CacheResult {
    outcome: CacheOutcome = CacheOutcome.Write,
    cached_tokens: i64 = 0,
    processed_tokens: i64 = 0,
    written_tokens: i64 = 0,
    has_cost: bool = false,
    cost: f64 = 0.0,
    has_first_token_ms: bool = false,
    first_token_ms: i64 = 0,
}

struct CacheRequest {
    id: u8[..48] = [],
    label: u8[..64] = [],
    message_tokens: i64 = 0,
    has_result: bool = false,
    result: CacheResult = CacheResult {},
}

enum CacheState {
    Empty,
    Available,
    Expired,
}

struct CacheSnapshot {
    requests: CacheRequest[..64] = [],
    state: CacheState = CacheState.Empty,
    cached_tokens: i64 = 0,
    has_expires: bool = false,
    expires_in_seconds: i64 = 0,
}

struct PromptCacheAction {
    valid: bool = false,
    id: u64 = 0,
    request: u8[..48] = [],
    has_change_segment: bool = false,
    change_segment: u8[..48] = [],
}

struct PromptCache {
    segments: CacheSegment[..24] = [],
    snapshot: CacheSnapshot = CacheSnapshot { .. },
    simulated: bool = true,
    model: u8[..64] = [],
    has_change_segment: bool = false,
    change_segment: u8[..48] = [],
    change_armed: bool = false,
    next_id: u64 = 0,
    has_pending: bool = false,
    pending: PromptCacheAction = PromptCacheAction {},
    last_action: PromptCacheAction = PromptCacheAction {},
    has_failure: bool = false,
    failure: u8[..128] = [],
    highlight: kui_ui::Slide = kui_ui::Slide {},
    has_sample: bool = false,
    sample: CacheSnapshot = CacheSnapshot { .. },
    playing: bool = false,
    ticks: i64 = 0,
    // Demo-only driver state (untouched by host-driven render)
    demo_zh: bool = false,
    demo_last_tick: f64 = 0.0,
    demo_pending_id: u64 = 0,
    demo_pending_at: f64 = 0.0,
}

fn copy_u8_48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 48);
    while i < n { dst.push(s[i]); i += 1; }
}

fn copy_u8_64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 64);
    while i < n { dst.push(s[i]); i += 1; }
}

fn copy_u8_128(dst: u8[..128]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 128);
    while i < n { dst.push(s[i]); i += 1; }
}

fn clone_snapshot(src: const CacheSnapshot&) -> CacheSnapshot {
    var out = CacheSnapshot {
        state: src.state,
        cached_tokens: src.cached_tokens,
        has_expires: src.has_expires,
        expires_in_seconds: src.expires_in_seconds,
        ..
    };
    out.requests.resize(src.requests.len, CacheRequest { .. });
    var i: i64 = 0;
    while i < src.requests.len {
        out.requests[i] = src.requests[i];
        i += 1;
    }
    out
}

fn clone_segments(src: const CacheSegment[:]) -> CacheSegment[..24] {
    var out: CacheSegment[..24] = [];
    let n = min(src.len, 24);
    out.resize(n, CacheSegment { .. });
    var i: i64 = 0;
    while i < n {
        out[i] = src[i];
        i += 1;
    }
    out
}

fn cache_segment_new(id: const u8[:], label: const u8[:], tokens: i64, color: kgpui::Hsla) -> CacheSegment {
    var seg = CacheSegment { tokens: max(0, tokens), color: color, .. };
    copy_u8_48(seg.id, id);
    copy_u8_64(seg.label, label);
    seg
}

fn cache_result_new(outcome: CacheOutcome, cached_tokens: i64, processed_tokens: i64, written_tokens: i64) -> CacheResult {
    CacheResult {
        outcome: outcome,
        cached_tokens: max(0, cached_tokens),
        processed_tokens: max(0, processed_tokens),
        written_tokens: max(0, written_tokens),
        has_cost: false,
        cost: 0.0,
        has_first_token_ms: false,
        first_token_ms: 0,
    }
}

fn with_cost(res: CacheResult, cost: f64) -> CacheResult {
    CacheResult { has_cost: true, cost: cost, ..res }
}

fn with_first_token_ms(res: CacheResult, ms: i64) -> CacheResult {
    CacheResult { has_first_token_ms: true, first_token_ms: max(0, ms), ..res }
}

fn cache_request_new(id: const u8[:], label: const u8[:], message_tokens: i64) -> CacheRequest {
    var req = CacheRequest { message_tokens: max(0, message_tokens), has_result: false, .. };
    copy_u8_48(req.id, id);
    copy_u8_64(req.label, label);
    req
}

fn with_result(req: CacheRequest, res: CacheResult) -> CacheRequest {
    CacheRequest { has_result: true, result: res, ..req }
}

fn cache_snapshot_new(requests: const CacheRequest[:]) -> CacheSnapshot {
    var snap = CacheSnapshot {
        state: CacheState.Empty,
        cached_tokens: 0,
        has_expires: false,
        expires_in_seconds: 0,
        ..
    };
    snap.requests.resize(requests.len, CacheRequest { .. });
    var i: i64 = 0;
    while i < requests.len {
        snap.requests[i] = requests[i];
        i += 1;
    }
    snap
}

fn new(segments: const CacheSegment[:], snapshot: const CacheSnapshot&) -> PromptCache {
    var st = PromptCache {
        simulated: true,
        highlight: kui_ui::slide_new(0.0),
        playing: false,
        ..
    };
    st.segments = clone_segments(segments);
    st.snapshot = clone_snapshot(snapshot);
    st
}

fn with_model(st: PromptCache, name: const u8[:]) -> PromptCache {
    var out = st;
    copy_u8_64(out.model, name);
    out
}

fn with_sample_playback(st: PromptCache, autoplay: bool) -> PromptCache {
    var out = st;
    out.has_sample = true;
    out.sample = clone_snapshot(out.snapshot);
    out.playing = autoplay;
    out
}

fn with_recorded(st: PromptCache, recorded: bool) -> PromptCache {
    var out = st;
    out.simulated = !recorded;
    out
}

fn with_change_segment(st: PromptCache, id: const u8[:]) -> PromptCache {
    var out = st;
    out.has_change_segment = id.len > 0;
    copy_u8_48(out.change_segment, id);
    out
}

fn find_change_segment_index(st: const PromptCache&) -> i64 {
    if !st.has_change_segment { return -1; }
    var i: i64 = 0;
    while i < st.segments.len {
        if st.segments[i].id == st.change_segment { return i; }
        i += 1;
    }
    -1
}

fn set_snapshot(st: PromptCache&, snapshot: const CacheSnapshot&, rm: bool = false) {
    st.snapshot = clone_snapshot(snapshot);
    st.highlight.reset(0.0);
    st.highlight.duration(1.0, 0.52, rm);
}

fn set_segments(st: PromptCache&, segments: const CacheSegment[:]) {
    st.segments = clone_segments(segments);
    if find_change_segment_index(st) < 0 {
        st.change_armed = false;
    }
}

fn set_change_armed(st: PromptCache&, armed: bool) {
    if !st.has_pending && find_change_segment_index(st) >= 0 && st.change_armed != armed {
        st.change_armed = armed;
    }
}

fn request_next(st: PromptCache&) -> PromptCacheAction {
    if st.has_pending { return PromptCacheAction {}; }
    var target: i64 = -1;
    var i: i64 = 0;
    while i < st.snapshot.requests.len {
        if !st.snapshot.requests[i].has_result { target = i; break; }
        i += 1;
    }
    if target < 0 { return PromptCacheAction {}; }
    st.next_id += 1;
    var act = PromptCacheAction {
        valid: true,
        id: st.next_id,
        has_change_segment: st.change_armed && st.has_change_segment,
        ..
    };
    copy_u8_48(act.request, st.snapshot.requests[target].id);
    if act.has_change_segment {
        copy_u8_48(act.change_segment, st.change_segment);
    }
    st.has_failure = false;
    st.failure.resize(0);
    st.has_pending = true;
    st.pending = act;
    st.last_action = act;
    act
}

fn resolve_ok(
    st: PromptCache&,
    id: u64,
    result: CacheResult,
    state: CacheState,
    cached_tokens: i64,
    has_expires: bool,
    expires_in_seconds: i64,
    rm: bool = false,
) -> bool {
    if !st.has_pending || st.pending.id != id { return false; }
    let act = st.pending;
    st.has_pending = false;
    var i: i64 = 0;
    while i < st.snapshot.requests.len {
        if st.snapshot.requests[i].id == act.request {
            st.snapshot.requests[i].has_result = true;
            st.snapshot.requests[i].result = result;
            break;
        }
        i += 1;
    }
    st.snapshot.state = state;
    st.snapshot.cached_tokens = max(0, cached_tokens);
    st.snapshot.has_expires = has_expires;
    st.snapshot.expires_in_seconds = if has_expires { max(0, expires_in_seconds) } else { 0 };
    st.change_armed = false;
    st.highlight.reset(0.0);
    st.highlight.duration(1.0, 0.52, rm);
    true
}

fn resolve_err(st: PromptCache&, id: u64, err_msg: const u8[:]) -> bool {
    if !st.has_pending || st.pending.id != id { return false; }
    st.has_pending = false;
    st.has_failure = true;
    copy_u8_128(st.failure, err_msg);
    true
}

fn advance_sample(st: PromptCache&) -> bool {
    if !st.has_sample || !st.playing || st.has_pending || st.has_failure {
        return false;
    }
    var changed = false;
    st.ticks += 1;
    if st.snapshot.state == CacheState.Available && (st.ticks % 4) == 0 && st.snapshot.has_expires {
        st.snapshot.expires_in_seconds = max(0, st.snapshot.expires_in_seconds - 3);
        if st.snapshot.expires_in_seconds == 0 {
            st.snapshot.state = CacheState.Expired;
            st.snapshot.cached_tokens = 0;
        }
        changed = true;
    }
    var has_unsent = false;
    var i: i64 = 0;
    while i < st.snapshot.requests.len {
        if !st.snapshot.requests[i].has_result { has_unsent = true; break; }
        i += 1;
    }
    if st.ticks >= 7 && has_unsent {
        st.ticks = 0;
        let _ = request_next(st);
        changed = true;
    }
    if st.snapshot.state == CacheState.Expired && !has_unsent {
        st.playing = false;
        changed = true;
    }
    changed
}

fn rewind(st: PromptCache&) {
    if !st.has_sample { return; }
    st.has_pending = false;
    st.has_failure = false;
    st.failure.resize(0);
    st.change_armed = false;
    st.playing = false;
    st.ticks = 0;
    st.snapshot = clone_snapshot(st.sample);
    st.highlight.reset(0.0);
}

fn match_brand_mark(name: const u8[:]) -> kui::BrandMark, bool {
    var lower: u8[..64] = [];
    var i: i64 = 0;
    while i < name.len && lower.len < 64 {
        let b = name[i];
        if b >= 'A' && b <= 'Z' { lower.push(b + 32); } else { lower.push(b); }
        i += 1;
    }
    if lower == "claude" || lower == "anthropic" || (lower.len >= 7 && lower[0..7] == "claude ") {
        return kui::BrandMark.Claude, true;
    }
    if lower == "openai" || lower == "chatgpt" || lower == "gpt"
        || (lower.len >= 4 && (lower[0..4] == "gpt-" || lower[0..4] == "gpt ")) {
        return kui::BrandMark.OpenAi, true;
    }
    if lower == "gemini" || lower == "google gemini" || lower == "google ai"
        || (lower.len >= 7 && lower[0..7] == "gemini ") {
        return kui::BrandMark.Gemini, true;
    }
    if lower == "mistral" || lower == "mistral ai" || (lower.len >= 8 && lower[0..8] == "mistral ") {
        return kui::BrandMark.Mistral, true;
    }
    if lower == "deepseek" || (lower.len >= 9 && lower[0..9] == "deepseek ") {
        return kui::BrandMark.DeepSeek, true;
    }
    if lower == "meta" || (lower.len >= 6 && lower[0..6] == "llama ") {
        return kui::BrandMark.Meta, true;
    }
    if lower == "qwen" || (lower.len >= 5 && lower[0..5] == "qwen ") {
        return kui::BrandMark.Qwen, true;
    }
    if lower == "xai" || lower == "x.ai" || lower == "grok" || (lower.len >= 5 && lower[0..5] == "grok ") {
        return kui::BrandMark.XAi, true;
    }
    if lower == "kense" || lower == "kense assistant" { return kui::BrandMark.Kense, true; }
    return kui::BrandMark.Kense, false;
}

fn outcome_label(ui: const kui_ui::Ui&, o: CacheOutcome) -> const u8[:] {
    match o {
        Write => kui::tr(ui, "Cache write", "写入缓存"),
        Hit => kui::tr(ui, "Cache hit", "命中缓存"),
        Partial => kui::tr(ui, "Partial hit", "部分命中"),
        Miss => kui::tr(ui, "Cache miss", "未命中"),
    }
}

fn format_usd4(v: f64) -> u8[..24] {
    var out: u8[..24] = [];
    if !is_finite(v) || v < 0.0 {
        out.append("—");
        return out;
    }
    let scaled = round(v * 10000.0) as i64;
    let whole = scaled / 10000;
    let frac = scaled % 10000;
    let zpad = if frac < 10 { "000" } else if frac < 100 { "00" } else if frac < 1000 { "0" } else { "" };
    let s = str("$", whole, ".", zpad, frac);
    var i: i64 = 0;
    let n = min(s.len, 24);
    while i < n { out.push(s[i]); i += 1; }
    out
}

fn format_mmss(secs: i64) -> u8[..16] {
    let clamped = max(0, secs);
    let m = clamped / 60;
    let s = clamped % 60;
    var out: u8[..16] = [];
    let txt = if s < 10 { str(m, ":0", s) } else { str(m, ":", s) };
    var i: i64 = 0;
    let n = min(txt.len, 16);
    while i < n { out.push(txt[i]); i += 1; }
    out
}

fn control_btn(ui: kui_ui::Ui&, id: u64, label: const u8[:], glyph: kui::Glyph, p: kui::Paint, r: f32) -> kui_ui::El {
    kui_ui::div(ui)
        .id_u64(id)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .size(36.0)
        .flex_none()
        .rounded(r)
        .bg(p.panel)
        .hover_bg(p.hover)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(kui::glyph_icon(ui, glyph, 16.0, p.ink))
}

fn render(st: PromptCache&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash("prompt-cache");
    let play_id = kui_ui::eid_hash("cache-control-0");
    let next_id = kui_ui::eid_hash("cache-control-1");
    let reset_id = kui_ui::eid_hash("cache-control-2");
    let change_id = kui_ui::eid_hash("cache-change");
    let retry_id = kui_ui::eid_hash("cache-retry");

    if st.has_sample && ui.was_clicked(play_id) {
        st.playing = !st.playing;
    }
    if ui.was_clicked(next_id) {
        st.playing = false;
        let _ = request_next(st);
    }
    if st.has_sample && ui.was_clicked(reset_id) {
        rewind(st);
    }
    if ui.was_clicked(change_id) {
        set_change_armed(st, !st.change_armed);
    }
    if st.has_failure && ui.was_clicked(retry_id) {
        let _ = request_next(st);
    }

    let ready = !st.has_pending;
    let raw_prog, h_anim = st.highlight.value(rm);
    if h_anim { ui.request_animation_frame(); }
    let progress = kui_ui::clamp01(raw_prog);

    let compact = ui.viewport_w < 540.0;
    let side_by_side = ui.viewport_w >= 730.0;

    var total_sqrt: f32 = 0.0;
    var si: i64 = 0;
    while si < st.segments.len {
        total_sqrt += sqrt(st.segments[si].tokens as f32);
        si += 1;
    }
    if total_sqrt < 1.0 { total_sqrt = 1.0; }

    // Legend row
    var legend = kui_ui::div(ui).w_full().flex_row().flex_wrap().items_center().gap(16.0);
    si = 0;
    while si < st.segments.len {
        let seg = st.segments[si];
        legend = legend.child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(kui_ui::div(ui).size(10.0).flex_none().rounded(3.0).bg(seg.color))
                .child(kui_ui::text_el(ui, str(seg.label, " ", seg.tokens)).text_size(12.0).line_height(16.8).text_color(p.secondary).whitespace_nowrap())
        );
        si += 1;
    }

    // Cache status box
    let state_lbl = match st.snapshot.state {
        Empty => kui::tr(ui, "Empty", "空"),
        Available => kui::tr(ui, "Available", "可用"),
        Expired => kui::tr(ui, "Expired", "已过期"),
    };
    var cache_seg_bar = kui_ui::div(ui).w_full().h(10.0).flex_row().gap(3.0);
    si = 0;
    while si < st.segments.len {
        let seg = st.segments[si];
        let frac = sqrt(seg.tokens as f32) / total_sqrt;
        cache_seg_bar = cache_seg_bar.child(
            kui_ui::div(ui)
                .h_full()
                .w_pct(frac)
                .min_w(0.0)
                .rounded(3.0)
                .border_1()
                .border_color(seg.color.opacity(0.46))
                .bg(seg.color.opacity(if st.snapshot.state == CacheState.Available { 0.42 } else { 0.16 }))
        );
        si += 1;
    }

    var cache_box = kui_ui::div(ui)
        .flex_none()
        .w_full()
        .when(side_by_side) { it.w(155.0) }
        .flex_col()
        .gap(8.0)
        .p(12.0)
        .border_1()
        .border_color(p.line)
        .rounded(r)
        .bg(p.stage)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .gap(6.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Cache", "缓存")).text_size(15.0).line_height(20.0).font_semibold().text_color(p.ink))
                .child(kui_ui::text_el(ui, state_lbl).text_size(12.0).line_height(16.8).text_color(p.secondary).whitespace_nowrap())
        )
        .child(cache_seg_bar)
        .child(kui_ui::text_el(ui, str(st.snapshot.cached_tokens, " ", kui::tr(ui, "tokens cached", "个 token 已缓存"))).text_size(12.0).line_height(16.8).text_color(p.secondary));

    if st.snapshot.has_expires {
        let filled = kui_ui::clamp01(st.snapshot.expires_in_seconds / 300.0);
        let mmss = format_mmss(st.snapshot.expires_in_seconds);
        cache_box = cache_box
            .child(kui_ui::text_el(ui, str(kui::tr(ui, "Expires in", "有效期剩余"), " ", mmss)).text_size(12.0).line_height(16.8).text_color(p.secondary))
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .h(3.0)
                    .rounded_full()
                    .bg(p.line)
                    .overflow_hidden()
                    .child(kui_ui::div(ui).h_full().w_pct(filled).rounded_full().bg(p.bright))
            );
    }

    // Request rows
    var tot_cached: i64 = 0;
    var tot_processed: i64 = 0;
    var tot_cost: f64 = 0.0;
    var tot_done: i64 = 0;

    var reqs_col = kui_ui::div(ui).w_full().flex_col().gap(16.0);
    var ri: i64 = 0;
    while ri < st.snapshot.requests.len {
        let req = st.snapshot.requests[ri];
        var summary_buf: u8[..128] = [];
        var cost_buf: u8[..24] = [];
        var lat_buf: u8[..24] = [];
        var cached_rem: i64 = 0;

        if req.has_result {
            let res = req.result;
            tot_cached += res.cached_tokens;
            tot_processed += res.processed_tokens;
            if res.has_cost && is_finite(res.cost) && res.cost >= 0.0 {
                tot_cost += res.cost;
                cost_buf = format_usd4(res.cost);
            } else {
                cost_buf.append("—");
            }
            tot_done += 1;
            cached_rem = res.cached_tokens;
            let s = str(
                outcome_label(ui, res.outcome), " · ",
                res.cached_tokens, " ", kui::tr(ui, "cached", "缓存"), " · ",
                res.processed_tokens, " ", kui::tr(ui, "processed", "处理"),
            );
            copy_u8_128(summary_buf, s);
            if res.has_first_token_ms {
                let ls = str(res.first_token_ms, " ms");
                var k: i64 = 0;
                while k < min(ls.len, 24) { lat_buf.push(ls[k]); k += 1; }
            } else {
                lat_buf.append("—");
            }
        } else {
            copy_u8_128(summary_buf, kui::tr(ui, "Not sent", "尚未发送"));
            cost_buf.append("—");
            lat_buf.append("—");
        }

        var bars = kui_ui::div(ui).w_full().h(12.0).flex_row().gap(2.0);
        si = 0;
        while si < st.segments.len {
            let seg = st.segments[si];
            let hit = min(cached_rem, seg.tokens);
            cached_rem -= hit;
            let denom = max(1, seg.tokens) as f32;
            let hit_frac = kui_ui::clamp01(hit / denom);
            let seg_w = sqrt(seg.tokens as f32) / total_sqrt * 0.85;
            var seg_bar = kui_ui::div(ui)
                .h_full()
                .w_pct(seg_w)
                .rounded(4.0)
                .overflow_hidden()
                .bg(seg.color.opacity(if req.has_result { 0.53 + progress * 0.25 } else { 0.18 }));
            if hit_frac > 0.0 {
                seg_bar = seg_bar.child(
                    kui_ui::div(ui)
                        .h_full()
                        .w_pct(hit_frac)
                        .bg(p.panel)
                        .border_1()
                        .border_color(seg.color.opacity(0.80))
                        .rounded(4.0)
                );
            }
            bars = bars.child(seg_bar);
            si += 1;
        }
        bars = bars.child(
            kui_ui::div(ui).h_full().flex_1().rounded(4.0).bg(p.secondary.opacity(if req.has_result { 0.65 } else { 0.20 }))
        );

        let aria_row = str(req.label, " · ", summary_buf, " · ", cost_buf, " · ", lat_buf);
        reqs_col = reqs_col.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_index(base, 20 + ri))
                .role(kgpui::Role.ListItem)
                .aria_label(aria_row)
                .w_full()
                .flex_col()
                .gap(6.0)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .justify_between()
                        .gap(8.0)
                        .child(kui_ui::text_el(ui, req.label).text_size(14.0).text_color(p.ink).whitespace_nowrap())
                        .child(kui_ui::text_el(ui, summary_buf).text_size(12.0).line_height(16.8).text_color(p.secondary).truncate())
                )
                .child(bars)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .justify_between()
                        .gap(8.0)
                        .child(kui_ui::text_el(ui, str(kui::tr(ui, "Cost", "费用"), " ", cost_buf)).text_size(12.0).line_height(16.8).text_color(p.secondary).whitespace_nowrap())
                        .child(kui_ui::text_el(ui, str(kui::tr(ui, "First token", "首 token"), " ", lat_buf)).text_size(12.0).line_height(16.8).text_color(p.secondary).whitespace_nowrap())
                )
        );
        ri += 1;
    }

    // Controls: Play & Reset only in sample playback mode; Next always present
    let play_lbl = if st.playing { kui::tr(ui, "Pause", "暂停") } else { kui::tr(ui, "Play", "播放") };
    var controls = kui_ui::div(ui).flex_none().flex_row().items_center().gap(4.0);
    if st.has_sample {
        controls = controls.child(control_btn(ui, play_id, play_lbl, if st.playing { kui::Glyph.Pause } else { kui::Glyph.Play }, p, r));
    }
    controls = controls.child(control_btn(ui, next_id, kui::tr(ui, "Next request", "下一次请求"), kui::Glyph.Arrow, p, r));
    if st.has_sample {
        controls = controls.child(control_btn(ui, reset_id, kui::tr(ui, "Reset", "重置"), kui::Glyph.Undo, p, r));
    }

    var header_left = kui_ui::div(ui)
        .flex_col()
        .gap(4.0)
        .child(kui_ui::text_el(ui, kui::tr(ui, "Prompt cache", "提示缓存")).text_size(15.0).line_height(20.0).font_semibold().text_color(p.ink));

    if st.model.len > 0 {
        let bm, has_bm = match_brand_mark(st.model);
        var model_row = kui_ui::div(ui).flex_row().items_center().gap(6.0);
        if has_bm { model_row = model_row.child(kui::brand_mark_el(ui, bm, 14.0, p.ink)); }
        model_row = model_row.child(kui_ui::text_el(ui, st.model).text_size(12.0).line_height(16.8).text_color(p.secondary).whitespace_nowrap());
        header_left = header_left.child(model_row);
    }

    var main_split = kui_ui::div(ui).w_full().items_start().gap(12.0);
    if side_by_side { main_split = main_split.flex_row(); } else { main_split = main_split.flex_col(); }
    main_split = main_split
        .child(cache_box)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .w_full()
                .min_w(0.0)
                .flex_col()
                .gap(12.0)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .flex_wrap()
                        .gap(12.0)
                        .child(kui_ui::text_el(ui, kui::tr(ui, "■ Processed", "■ 已处理")).text_size(12.0).line_height(16.8).text_color(p.secondary).whitespace_nowrap())
                        .child(kui_ui::text_el(ui, kui::tr(ui, "□ From cache", "□ 来自缓存")).text_size(12.0).line_height(16.8).text_color(p.secondary).whitespace_nowrap())
                )
                .child(reqs_col)
        );

    var card = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .w_full()
        .max_w(760.0)
        .p(if compact { 16.0 } else { 24.0 })
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(20.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(header_left)
                .child(controls)
        )
        .child(legend)
        .child(main_split);

    let ch_idx = find_change_segment_index(st);
    if ch_idx >= 0 {
        let ch_lbl = str(kui::tr(ui, "Change", "修改"), " ", st.segments[ch_idx].label);
        card = card.child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .id_u64(change_id)
                        .role(kgpui::Role.Button)
                        .aria_label(ch_lbl)
                        .tab_index(0)
                        .selected(st.change_armed)
                        .h(36.0)
                        .px_pad(10.0)
                        .flex_none()
                        .rounded(r)
                        .bg(if st.change_armed { p.bright } else { p.panel })
                        .hover_bg(if st.change_armed { kui::primary_hover(p, 0.12) } else { p.hover })
                        .opacity(if !ready { 0.45 } else { 1.0 })
                        .flex_row()
                        .items_center()
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .child(kui_ui::text_el(ui, ch_lbl).text_size(14.0).font_medium().text_color(if st.change_armed { p.inverse } else { p.ink }).whitespace_nowrap())
                )
        );
    }

    if tot_done > 0 {
        let tot_usd = format_usd4(tot_cost);
        var totals_row = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .flex_wrap()
            .justify_between()
            .gap(8.0)
            .pt(12.0)
            .border_t_1()
            .border_color(p.line)
            .child(kui_ui::text_el(ui, str(kui::tr(ui, "From cache", "来自缓存"), " ", tot_cached)).text_size(12.0).line_height(16.8).text_color(p.secondary).whitespace_nowrap())
            .child(kui_ui::text_el(ui, str(kui::tr(ui, "Processed", "已处理"), " ", tot_processed)).text_size(12.0).line_height(16.8).text_color(p.secondary).whitespace_nowrap());
        if st.simulated {
            totals_row = totals_row.child(
                kui_ui::text_el(ui, str(kui::tr(ui, "Total cost", "累计成本"), " ", tot_usd)).text_size(12.0).line_height(16.8).text_color(p.secondary).whitespace_nowrap()
            );
        }
        card = card.child(totals_row);
    }

    if !ready {
        card = card.child(
            kui_ui::text_el(ui, kui::tr(ui, "Waiting for host confirmation…", "等待宿主确认…")).text_size(12.0).line_height(16.8).text_color(p.secondary)
        );
    }

    if st.has_failure {
        let retry_lbl = kui::tr(ui, "Retry", "重试");
        card = card.child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(8.0)
                .child(kui_ui::text_el(ui, st.failure).text_size(14.0).text_color(p.danger))
                .child(
                    kui_ui::div(ui)
                        .id_u64(retry_id)
                        .role(kgpui::Role.Button)
                        .aria_label(retry_lbl)
                        .tab_index(0)
                        .h(36.0)
                        .px_pad(10.0)
                        .flex_none()
                        .rounded(r)
                        .bg(p.panel)
                        .hover_bg(p.hover)
                        .flex_row()
                        .items_center()
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .child(kui_ui::text_el(ui, retry_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
                )
        );
    }

    card
}

var preview_states: PromptCache[24] = [PromptCache { .. }; 24];

fn build_demo_state(ui: const kui_ui::Ui&, now: f64, rm: bool) -> PromptCache {
    var segs: CacheSegment[>..] = [];
    segs.push(cache_segment_new("tools", kui::tr(ui, "Tools", "工具"), 3800, kui_ui::rgb(0xcf8a1b)));
    segs.push(cache_segment_new("system", kui::tr(ui, "System prompt", "系统提示"), 2400, kui_ui::rgb(0x743d9d)));
    segs.push(cache_segment_new("docs", kui::tr(ui, "Documents", "文档"), 36200, kui_ui::rgb(0x008b74)));
    segs.push(cache_segment_new("conversation", kui::tr(ui, "Conversation", "对话"), 6000, kui_ui::rgb(0x2877be)));

    let msgs: i64[4] = [180, 240, 410, 150];
    var reqs: CacheRequest[>..] = [];
    var i: i64 = 0;
    while i < 4 {
        reqs.push(cache_request_new(
            str("request-", i + 1),
            str(kui::tr(ui, "Request", "请求"), " ", i + 1),
            msgs[i],
        ));
        i += 1;
    }
    let init_snap = cache_snapshot_new(reqs);
    var st = new(segs, init_snap)
        .with_model("Claude Sonnet 5.5")
        .with_change_segment("system")
        .with_sample_playback(!rm);
    st.demo_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    st.demo_last_tick = now;
    st
}

fn demo_resolve_pending(st: PromptCache&, rm: bool) {
    if !st.has_pending { return; }
    let act = st.pending;
    var index: i64 = 1;
    if act.request == "request-2" { index = 2; }
    else if act.request == "request-3" { index = 3; }
    else if act.request == "request-4" { index = 4; }
    let prefix: i64 = 48400;
    let msgs: i64[4] = [180, 240, 410, 150];
    let message = msgs[min(3, max(0, index - 1))];
    var kind = CacheOutcome.Hit;
    var cached: i64 = prefix;
    if index == 1 {
        kind = CacheOutcome.Write;
        cached = 0;
    } else if act.has_change_segment {
        kind = CacheOutcome.Partial;
        cached = 3800;
    }
    let written = prefix - cached;
    let processed = written + message;
    let cost = (cached * 0.20 + written * 2.50 + message * 2.00) / 1000000.0;
    let ttft = 420 + processed / 40 + cached / 500;
    let res = cache_result_new(kind, cached, processed, written)
        .with_cost(cost)
        .with_first_token_ms(ttft);
    let _ = resolve_ok(st, act.id, res, CacheState.Available, prefix, true, 300, rm);
    st.demo_pending_id = 0;
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let g_demo .= preview_states[ui.preview_slot];
    let now = kui_ui::now_secs();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    if kui_ui::begin_demo(ui, "demo:prompt_cache:session") || g_demo.demo_zh != is_zh {
        g_demo = build_demo_state(ui, now, rm);
    }

    // Track simulated async 420ms roundtrip for pending host action
    if g_demo.has_pending {
        if g_demo.demo_pending_id != g_demo.pending.id {
            g_demo.demo_pending_id = g_demo.pending.id;
            g_demo.demo_pending_at = now;
        }
        if now - g_demo.demo_pending_at >= 0.42 || rm {
            demo_resolve_pending(g_demo, rm);
        } else {
            ui.request_animation_frame();
        }
    }

    // Drive 250ms sample playback tick in demo wrapper
    if g_demo.playing && !g_demo.has_pending && !g_demo.has_failure && !rm {
        if now - g_demo.demo_last_tick >= 0.25 {
            g_demo.demo_last_tick = now;
            let _ = advance_sample(g_demo);
            if g_demo.has_pending && g_demo.demo_pending_id != g_demo.pending.id {
                g_demo.demo_pending_id = g_demo.pending.id;
                g_demo.demo_pending_at = now;
            }
        }
        ui.request_animation_frame();
    }

    let card = render(g_demo, ui);
    // If render triggered a new pending action via click, mark its start time
    if g_demo.has_pending && g_demo.demo_pending_id != g_demo.pending.id {
        g_demo.demo_pending_id = g_demo.pending.id;
        g_demo.demo_pending_at = now;
        ui.request_animation_frame();
    }

    let p = kui::paint_get();
    kui_ui::div(ui)
        .w_full()
        .p(if ui.viewport_w < 540.0 { 8.0 } else { 14.0 })
        .flex_col()
        .items_center()
        .justify_center()
        .gap(10.0)
        .child(card)
        .child(
            kui_ui::text_el(ui, kui::tr(
                ui,
                "Simulated cache outcomes and sample prices",
                "模拟缓存结果与示例价格",
            )).text_size(12.0).text_color(p.secondary)
        )
}
