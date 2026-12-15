// SpeculativeDecoding — Interactive speculative decoding explainer with seeded draft/target simulation,
// animated verification sweep, flying tokens, rejected strike-through & target replacement, target-only comparison,
// AnimatedCounter speedup/acceptance/tokens-per-pass stats, and draggable/keyboard draft-length slider (2..8).
// Exact 1:1 pure-K source-to-source port of KUI registry/src/components/speculative_decoding.rs
// and apps/story/src/extra_story/speculative.rs.

namespace kui_speculative_decoding;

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
import components.animated_counter;

let STAGGER: f32 = 0.020;
let FLIGHT: f32 = 0.26;

struct DecodeToken {
    text_en: u8[..24] = [],
    text_zh: u8[..24] = [],
    ease: f32 = 0.85,
    has_miss: bool = false,
    miss_en: u8[..24] = [],
    miss_zh: u8[..24] = [],
}

struct DecodeRound {
    draft_count: i64 = 0,
    draft_en: (u8[..24])[8] = [[], [], [], [], [], [], [], []],
    draft_zh: (u8[..24])[8] = [[], [], [], [], [], [], [], []],
    accepted: i64 = 0,
    has_target: bool = false,
    target_en: u8[..24] = [],
    target_zh: u8[..24] = [],
}

enum DecodeStatus {
    Ready,
    Loading,
    Failed,
}

enum SpeculativeEvent {
    None,
    Completed,
    Retry,
    PlaybackChanged,
    DraftLengthChanged,
    CompareChanged,
}

struct DecodeStats {
    passes: i64 = 0,
    drafted: i64 = 0,
    accepted: i64 = 0,
    tokens: i64 = 0,
    acceptance: f32 = 0.0,
    tokens_per_pass: f32 = 0.0,
    speedup: f32 = 0.0,
}

struct Beat {
    start: f32 = 0.0,
    drafted: f32 = 0.0,
    swept: f32 = 0.0,
    end: f32 = 0.0,
    first_token: i64 = 0,
    token_count: i64 = 0,
}

struct OutputToken {
    text_en: u8[..24] = [],
    text_zh: u8[..24] = [],
    draft: bool = false,
    round_idx: i64 = 0,
    slot_idx: i64 = 0,
    start: f32 = 0.0,
}

struct WordRange {
    start: i64 = 0,
    end: i64 = 0,
}

struct Plan {
    beats: Beat[..32] = [],
    tokens: OutputToken[..48] = [],
    words: WordRange[..48] = [],
    totals: DecodeStats[..32] = [],
}

struct ModelPaint {
    draft: kgpui::Hsla,
    target: kgpui::Hsla,
    theme: kui::Paint,
}

struct Moment {
    time: f32 = 0.0,
    round: Beat = Beat {},
    reduced: bool = false,
}

root struct SpeculativeDecoding {
    initialized: bool = false,
    recorded: bool = false,
    autoplay: bool = true,
    retry_enabled: bool = true,
    visible: bool = true,
    title_text: u8[..64] = [],
    draft_label: u8[..48] = [],
    target_label: u8[..48] = [],
    error_text: u8[..128] = [],
    tokens: DecodeToken[>..] = [],
    rounds: DecodeRound[>..] = [],
    plan: Plan = Plan { .. },
    status: DecodeStatus = DecodeStatus.Ready,
    compare: bool = false,
    draft_length: i64 = 4,
    seed: u64 = 12,
    elapsed: f32 = 0.0,
    has_last_frame: bool = false,
    last_frame_secs: f64 = 0.0,
    playing: bool = false,
    started: bool = false,
    completed: bool = false,
    draft_cost: f32 = 0.1,
    pass_dur: f32 = 0.64,
    lanes_slide: kui_ui::Slide = kui_ui::Slide {},
    lanes_sized: bool = false,
    compare_knob: kui_ui::Slide = kui_ui::Slide {},
    compare_height: kui_ui::Slide = kui_ui::Slide {},
    stat_speedup: kui_animated_counter::AnimatedCounter = kui_animated_counter::AnimatedCounter { id_str: "decode-stat-speedup", .. },
    stat_accept: kui_animated_counter::AnimatedCounter = kui_animated_counter::AnimatedCounter { id_str: "decode-stat-accept", .. },
    stat_tpp: kui_animated_counter::AnimatedCounter = kui_animated_counter::AnimatedCounter { id_str: "decode-stat-tpp", .. },
    last_event: SpeculativeEvent = SpeculativeEvent.None,
}

fn set_u8_24(dst: u8[..24]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 24);
    while i < n { dst.push(s[i]); i += 1; }
}
fn set_u8_48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 48);
    while i < n { dst.push(s[i]); i += 1; }
}
fn set_u8_64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 64);
    while i < n { dst.push(s[i]); i += 1; }
}
fn set_u8_128(dst: u8[..128]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 128);
    while i < n { dst.push(s[i]); i += 1; }
}

fn trim_leading_space(s: const u8[:]) -> const u8[:] {
    if s.len > 0 && s[0] == ' ' { return s[1..s.len]; }
    s
}

fn starts_word(s: const u8[:]) -> bool {
    if s.len == 0 { return true; }
    if s[0] == ' ' { return true; }
    // Punctuation attaches to previous word so commas/periods never orphan on a new line
    let b = s[0];
    if b == ',' || b == '.' || b == ';' || b == ':' || b == '!' || b == '?' || b == ')' || b == ']' {
        return false;
    }
    true
}

fn make_tok(en: const u8[:], zh: const u8[:], has_miss: bool, men: const u8[:], mzh: const u8[:]) -> DecodeToken {
    var t = DecodeToken {
        ease: if has_miss { 0.0 } else { 1.0 },
        has_miss: has_miss,
        ..
    };
    set_u8_24(t.text_en, en);
    set_u8_24(t.text_zh, zh);
    if has_miss {
        set_u8_24(t.miss_en, men);
        set_u8_24(t.miss_zh, mzh);
    }
    t
}

fn simulate_rounds(tokens: const DecodeToken[:], length: i64, seed: u64, out: DecodeRound[>..]&) {
    out.resize(0);
    let len_clamped = max(1, min(8, length));
    var cursor: i64 = 0;
    var random: u64 = seed;
    while cursor < tokens.len {
        let count = min(len_clamped, tokens.len - cursor - 1);
        var r = DecodeRound { draft_count: count, accepted: 0, has_target: false, .. };
        var acc: i64 = 0;
        var offset: i64 = 0;
        while offset < count {
            let tok = tokens[cursor + offset];
            random = random * 6364136223846793005 + 1442695040888963407;
            let chance = ((random >> 40) as f32) / 16777216.0;
            if chance < tok.ease {
                set_u8_24(r.draft_en[offset], tok.text_en);
                set_u8_24(r.draft_zh[offset], tok.text_zh);
                if acc == offset { acc += 1; }
            } else {
                if tok.has_miss {
                    set_u8_24(r.draft_en[offset], tok.miss_en);
                    set_u8_24(r.draft_zh[offset], tok.miss_zh);
                } else {
                    set_u8_24(r.draft_en[offset], " …");
                    set_u8_24(r.draft_zh[offset], "…");
                }
            }
            offset += 1;
        }
        r.accepted = min(acc, count);
        cursor += r.accepted;
        r.has_target = true;
        set_u8_24(r.target_en, tokens[cursor].text_en);
        set_u8_24(r.target_zh, tokens[cursor].text_zh);
        out.push(r);
        cursor += 1;
    }
}

fn build_plan(rounds: const DecodeRound[:], pass_dur: f32, draft_cost: f32, plan: Plan&) {
    plan.beats.resize(0);
    plan.tokens.resize(0);
    plan.words.resize(0);
    plan.totals.resize(0);
    var stats = DecodeStats {};
    plan.totals.push(stats);
    var start: f32 = 0.0;
    var ri: i64 = 0;
    while ri < rounds.len && plan.beats.len < 32 {
        let r = rounds[ri];
        let acc = min(r.accepted, r.draft_count);
        let t_add: i64 = if r.has_target { 1 } else { 0 };
        let count = acc + t_add;
        let drafted = start + r.draft_count * pass_dur * draft_cost;
        let swept = drafted + pass_dur * 0.60;
        let end = max(drafted + pass_dur, swept + FLIGHT + max(0, count - 1) * STAGGER);
        let first_tok = plan.tokens.len;
        plan.beats.push(Beat {
            start: start,
            drafted: drafted,
            swept: swept,
            end: end,
            first_token: first_tok,
            token_count: count,
        });
        var slot: i64 = 0;
        while slot < acc && plan.tokens.len < 48 {
            var ot = OutputToken { draft: true, round_idx: ri, slot_idx: slot, start: swept + slot * STAGGER, .. };
            set_u8_24(ot.text_en, r.draft_en[slot]);
            set_u8_24(ot.text_zh, r.draft_zh[slot]);
            plan.tokens.push(ot);
            slot += 1;
        }
        if r.has_target && plan.tokens.len < 48 {
            var ot = OutputToken { draft: false, round_idx: ri, slot_idx: acc, start: swept + acc * STAGGER, .. };
            set_u8_24(ot.text_en, r.target_en);
            set_u8_24(ot.text_zh, r.target_zh);
            plan.tokens.push(ot);
        }
        stats.passes += 1;
        stats.drafted += r.draft_count;
        stats.accepted += acc;
        stats.tokens += count;
        stats.acceptance = stats.accepted / max(1.0, stats.drafted as f32);
        stats.tokens_per_pass = stats.tokens / max(1.0, stats.passes as f32);
        stats.speedup = stats.tokens / max(0.01, stats.passes + stats.drafted * draft_cost);
        plan.totals.push(stats);
        start = end;
        ri += 1;
    }

    // Group tokens into word units so punctuation never wraps orphaned onto its own line
    var ti: i64 = 0;
    while ti < plan.tokens.len && plan.words.len < 48 {
        let wstart = ti;
        ti += 1;
        while ti < plan.tokens.len && !starts_word(plan.tokens[ti].text_en) {
            ti += 1;
        }
        plan.words.push(WordRange { start: wstart, end: ti });
    }
}

fn plan_text_en(plan: const Plan&, count: i64) -> u8[>..] {
    var out: u8[>..] = [];
    let lim = min(count, plan.tokens.len);
    var i: i64 = 0;
    while i < lim {
        out.append(plan.tokens[i].text_en);
        i += 1;
    }
    out
}

fn plan_end(plan: const Plan&) -> f32 {
    if plan.beats.len == 0 { return 0.0; }
    plan.beats[plan.beats.len - 1].end
}

fn total_end(st: const SpeculativeDecoding&) -> f32 {
    let pe = plan_end(st.plan);
    if st.compare {
        return max(pe, st.plan.tokens.len * st.pass_dur);
    }
    pe
}

fn plan_passed(plan: const Plan&, time: f32) -> i64 {
    var cnt: i64 = 0;
    var i: i64 = 0;
    while i < plan.beats.len {
        if plan.beats[i].end <= time { cnt += 1; } else { break; }
        i += 1;
    }
    cnt
}

fn moment_proposal(m: Moment, idx: i64, draft_len: i64) -> f32 {
    let step = (m.round.drafted - m.round.start) / max(1.0, draft_len as f32);
    let age = m.time - m.round.start - idx * step;
    if m.reduced { return if age >= 0.0 { 1.0 } else { 0.0 }; }
    kui_ui::standard_ease(kui_ui::clamp01(age / max(0.05, step)))
}

fn moment_sweep(m: Moment, idx: i64, draft_len: i64) -> f32 {
    let denom = max(0.001, m.round.swept - m.round.drafted);
    let sw = kui_ui::clamp01((m.time - m.round.drafted) / denom * max(1.0, draft_len as f32) - idx);
    if m.reduced { return if sw >= 1.0 { 1.0 } else { 0.0 }; }
    sw
}

fn moment_landing(m: Moment, start: f32) -> f32 {
    let prog = kui_ui::clamp01((m.time - start) / FLIGHT);
    if m.reduced { return if m.time >= start { 1.0 } else { 0.0 }; }
    prog
}

fn flight_curve(u_in: f32) -> f32 {
    let t = kui_ui::clamp01(u_in);
    kui_ui::clamp01((1.0 - (1.0 + 8.0 * t) * exp(-8.0 * t)) / 0.99698)
}

fn wrap_height(widths: const f32[:], line_width: f32, gap_x: f32, row_h: f32, gap_y: f32) -> f32 {
    if widths.len == 0 { return row_h; }
    var rows: i64 = 1;
    var x: f32 = 0.0;
    var i: i64 = 0;
    while i < widths.len {
        let w = widths[i];
        if x > 0.0 && x + gap_x + w > line_width {
            rows += 1;
            x = w;
        } else {
            x = if x > 0.0 { x + gap_x + w } else { w };
        }
        i += 1;
    }
    rows * row_h + (rows - 1) * gap_y
}

fn init_counters(st: SpeculativeDecoding&) {
    st.stat_speedup = kui_animated_counter::new("decode-stat-speedup", 0.0)
        .with_decimals(1).with_suffix("×").with_size(22.0).with_accessibility(false);
    st.stat_accept = kui_animated_counter::new("decode-stat-accept", 0.0)
        .with_decimals(0).with_suffix("%").with_size(22.0).with_accessibility(false);
    st.stat_tpp = kui_animated_counter::new("decode-stat-tpp", 0.0)
        .with_decimals(1).with_size(22.0).with_accessibility(false);
}

fn replan(st: SpeculativeDecoding&) {
    if !st.recorded {
        simulate_rounds(st.tokens, st.draft_length, st.seed, st.rounds);
    }
    build_plan(st.rounds, st.pass_dur, st.draft_cost, st.plan);
}

fn set_draft_length(st: SpeculativeDecoding&, dl: i64) {
    let clamped = max(2, min(8, dl));
    if st.draft_length == clamped { return; }
    st.draft_length = clamped;
    replan(st);
    st.elapsed = 0.0;
    st.completed = false;
    st.started = true;
    st.playing = true;
    st.has_last_frame = false;
    st.last_event = SpeculativeEvent.DraftLengthChanged;
}

fn set_compare(st: SpeculativeDecoding&, on: bool) {
    if st.compare == on { return; }
    st.compare = on;
    if on {
        if st.completed && st.elapsed < total_end(st) {
            st.playing = true;
            st.has_last_frame = false;
        }
    } else {
        if st.elapsed >= total_end(st) {
            st.elapsed = total_end(st);
            st.playing = false;
            st.has_last_frame = false;
        }
    }
    st.last_event = SpeculativeEvent.CompareChanged;
}

fn set_playing(st: SpeculativeDecoding&, on: bool) {
    if on && st.elapsed >= total_end(st) {
        st.elapsed = 0.0;
        st.completed = false;
    }
    st.playing = on;
    st.autoplay = false;
    if on { st.started = true; }
    st.has_last_frame = false;
    st.last_event = SpeculativeEvent.PlaybackChanged;
}

fn restart(st: SpeculativeDecoding&) {
    st.elapsed = 0.0;
    st.completed = false;
    st.started = true;
    st.playing = true;
    st.autoplay = false;
    st.has_last_frame = false;
    st.last_event = SpeculativeEvent.PlaybackChanged;
}

fn set_status(st: SpeculativeDecoding&, status: DecodeStatus, err: const u8[:] = "") {
    st.status = status;
    set_u8_128(st.error_text, err);
    if status != DecodeStatus.Ready {
        st.playing = false;
        st.has_last_frame = false;
    }
}

fn set_visible(st: SpeculativeDecoding&, vis: bool) {
    st.visible = vis;
}

fn init_from_rounds(st: SpeculativeDecoding&, rounds: const DecodeRound[:]) {
    st.initialized = true;
    st.recorded = true;
    st.status = DecodeStatus.Ready;
    st.error_text.resize(0);
    st.autoplay = false;
    st.retry_enabled = true;
    st.visible = true;
    st.started = false;
    st.completed = false;
    st.playing = false;
    st.compare = false;
    st.elapsed = 0.0;
    st.has_last_frame = false;
    st.draft_length = 4;
    st.seed = 12;
    st.draft_cost = 0.1;
    st.pass_dur = 0.64;
    st.lanes_sized = false;
    st.compare_knob = kui_ui::slide_new(0.0);
    st.compare_height = kui_ui::slide_new(0.0);
    st.lanes_slide = kui_ui::slide_new(72.0);
    st.last_event = SpeculativeEvent.None;
    st.tokens.resize(0);
    st.rounds.resize(rounds.len, DecodeRound { .. });
    var i: i64 = 0;
    while i < rounds.len {
        st.rounds[i] = rounds[i];
        i += 1;
    }
    init_counters(st);
    replan(st);
}

fn init_from_tokens(st: SpeculativeDecoding&, tokens: const DecodeToken[:], draft_length: i64 = 4, seed: u64 = 12) {
    st.initialized = true;
    st.recorded = false;
    st.status = DecodeStatus.Ready;
    st.error_text.resize(0);
    st.autoplay = true;
    st.retry_enabled = true;
    st.visible = true;
    st.started = false;
    st.completed = false;
    st.playing = false;
    st.compare = false;
    st.elapsed = 0.0;
    st.has_last_frame = false;
    st.draft_length = max(2, min(8, draft_length));
    st.seed = seed;
    st.draft_cost = 0.1;
    st.pass_dur = 0.64;
    st.lanes_sized = false;
    st.compare_knob = kui_ui::slide_new(0.0);
    st.compare_height = kui_ui::slide_new(0.0);
    st.lanes_slide = kui_ui::slide_new(72.0);
    st.last_event = SpeculativeEvent.None;
    st.tokens.resize(tokens.len, DecodeToken { .. });
    var i: i64 = 0;
    while i < tokens.len {
        st.tokens[i] = tokens[i];
        i += 1;
    }
    init_counters(st);
    replan(st);
}

fn build_default_tokens() -> DecodeToken[>..] {
    var toks: DecodeToken[>..] = [];
    toks.push(make_tok("Your", "你的", false, "", ""));
    toks.push(make_tok(" preview", "预览", false, "", ""));
    toks.push(make_tok(" deploy", "部署", true, " build", "构建"));
    toks.push(make_tok(" finished", "完成", false, "", ""));
    toks.push(make_tok(" in", "耗时", false, "", ""));
    toks.push(make_tok(" 42", "42", true, " 38", "38"));
    toks.push(make_tok(" seconds", "秒", false, "", ""));
    toks.push(make_tok(",", "，", false, "", ""));
    toks.push(make_tok(" and", "且", false, "", ""));
    toks.push(make_tok(" all", "全部", false, "", ""));
    toks.push(make_tok(" 318", "318", false, "", ""));
    toks.push(make_tok(" checks", "项检查", false, "", ""));
    toks.push(make_tok(" passed", "已通过", false, "", ""));
    toks.push(make_tok(",", "，", false, "", ""));
    toks.push(make_tok(" so", "所以", false, "", ""));
    toks.push(make_tok(" the", "这个", false, "", ""));
    toks.push(make_tok(" branch", "分支", true, " build", "构建"));
    toks.push(make_tok(" is", "已经", false, "", ""));
    toks.push(make_tok(" ready", "可以", false, "", ""));
    toks.push(make_tok(" to", "进行", false, "", ""));
    toks.push(make_tok(" merge", "合并", false, "", ""));
    toks.push(make_tok(".", "。", false, "", ""));
    toks
}

fn init_spec(st: SpeculativeDecoding&) {
    if st.initialized { return; }
    let toks = build_default_tokens();
    init_from_tokens(st, toks, 4, 12);
    st.autoplay = true;
}

fn render(st: SpeculativeDecoding&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let now = kui_ui::now_secs();
    st.last_event = SpeculativeEvent.None;

    let colors = ModelPaint {
        draft: if dark { kui_ui::rgb(0xb990f5) } else { kui_ui::rgb(0x7941a5) },
        target: if dark { kui_ui::rgb(0x6dbbff) } else { kui_ui::rgb(0x187bb4) },
        theme: p,
    };
    let base = kui_ui::eid_hash("speculative-decoding");
    let play_id = kui_ui::eid_hash("decode-play");
    let restart_id = kui_ui::eid_hash("decode-restart");
    let compare_id = kui_ui::eid_hash("decode-compare");
    let retry_id = kui_ui::eid_hash("decode-retry");
    let slider_track_id = kui_ui::eid_hash("decode-length-track");
    let slider_thumb_id = kui_ui::eid_hash("decode-length-thumb");

    let ready = st.status == DecodeStatus.Ready && st.plan.beats.len > 0;

    // Autoplay starts only when !rm && visible
    if st.autoplay && ready && st.visible {
        st.autoplay = false;
        if !rm {
            st.started = true;
            st.playing = true;
            st.has_last_frame = false;
        }
    }

    // Handle Retry / Play / Restart / Compare
    if ui.was_clicked(retry_id) && st.status == DecodeStatus.Failed {
        st.last_event = SpeculativeEvent.Retry;
    }
    if ready && ui.was_clicked(play_id) {
        set_playing(st, !st.playing);
    }
    if ready && ui.was_clicked(restart_id) {
        restart(st);
    }
    if ready && ui.was_clicked(compare_id) {
        set_compare(st, !st.compare);
    }

    // Draft-length Slider (2..8): keyboard + pointer drag
    if ready && !st.recorded {
        if ui.is_focused(slider_thumb_id) {
            var ev_i: i64 = 0;
            while ev_i < ui.events.len {
                let ev = ui.events[ev_i];
                if ev.kind == kui_ui::UiEventKind.KeyDown {
                    let k = ui.event_key_name(ev);
                    if k == "Left" || k == "Down" { set_draft_length(st, st.draft_length - 1); }
                    else if k == "Right" || k == "Up" { set_draft_length(st, st.draft_length + 1); }
                    else if k == "Home" { set_draft_length(st, 2); }
                    else if k == "End" { set_draft_length(st, 8); }
                }
                ev_i += 1;
            }
        }
        if ui.mouse_down_left && (ui.dragging_eid == slider_track_id || ui.dragging_eid == slider_thumb_id || ui.is_hovered(slider_track_id) || ui.is_hovered(slider_thumb_id)) {
            let tb = ui.bounds_of(slider_track_id);
            if tb.size.width > 1.0 {
                let u = kui_ui::clamp01((ui.mouse_pos.x - tb.origin.x) / tb.size.width);
                let val = 2 + (floor(u * 6.0 + 0.5) as i64);
                ui.focused_eid = slider_thumb_id;
                set_draft_length(st, val);
            }
        }
    }

    // Advance simulation clock — IMPORTANT: manual Play STILL advances under reduced_motion!
    if ready && st.playing && st.visible {
        if st.has_last_frame {
            var dt = (now - st.last_frame_secs) as f32;
            if dt < 0.0 { dt = 0.0; }
            if dt > 0.05 { dt = 0.05; }
            st.elapsed = min(total_end(st), st.elapsed + dt);
        }
        st.last_frame_secs = now;
        st.has_last_frame = true;
        if !st.completed && st.elapsed >= plan_end(st.plan) {
            st.completed = true;
            st.last_event = SpeculativeEvent.Completed;
        }
        if st.elapsed < total_end(st) {
            ui.request_animation_frame();
        } else {
            st.playing = false;
        }
    } else {
        st.has_last_frame = false;
    }

    let own_w = ui.bounds_of(base).size.width;
    let card_w = if own_w > 1.0 { own_w } else { min(720.0, max(240.0, ui.viewport_w - 24.0)) };
    let narrow = card_w < 560.0;
    let stacked_lanes = card_w < 640.0;
    let pad_px: f32 = if narrow { 16.0 } else { 24.0 };
    let inner_w = max(180.0, card_w - pad_px * 2.0 - 2.0);
    let line_w = if stacked_lanes { inner_w } else { max(160.0, inner_w - 136.0) };

    let time = st.elapsed;
    let done = plan_passed(st.plan, time);
    let finished = st.completed;
    let has_active = ready && done < st.plan.beats.len;
    let totals = if st.plan.totals.len > 0 { st.plan.totals[min(done, st.plan.totals.len - 1)] } else { DecodeStats {} };
    let baseline = min(st.plan.tokens.len, floor(time / max(0.01, st.pass_dur)) as i64);

    // Dynamic bilingual status description (including Loading / Failed / !started)
    var status_buf: u8[..128] = [];
    var status_shimmer: f32 = 1.0;
    if st.status == DecodeStatus.Loading {
        set_u8_128(status_buf, kui::tr(ui, "Loading decoding trace…", "正在加载解码记录…"));
        if !rm {
            status_shimmer = 0.65 + 0.35 * cos((now as f32) * 4.6);
            ui.request_animation_frame();
        }
    } else if st.status == DecodeStatus.Failed {
        set_u8_128(status_buf, if st.error_text.len > 0 { st.error_text } else { kui::tr(ui, "Could not load decoding trace.", "无法加载解码记录。") });
    } else if st.plan.beats.len == 0 {
        set_u8_128(status_buf, kui::tr(ui, "No rounds recorded", "暂无记录轮次"));
    } else if !st.started {
        let s: u8[>..] = if st.recorded {
            kui::tr(ui, "Recorded run", "已录制运行")
        } else if is_zh {
            str("草稿模型向前预测 ", st.draft_length, " 个 token，目标模型一次验证")
        } else {
            str("Draft guesses ", st.draft_length, " tokens ahead, target checks them in one pass")
        };
        set_u8_128(status_buf, s);
    } else if finished && st.compare && baseline < st.plan.tokens.len {
        let s = if is_zh { str("推测解码已用 ", done, " 次验证完成，仅目标模型仍在写入") }
                else { str("Speculation done in ", done, " passes, target alone still writing") };
        set_u8_128(status_buf, s);
    } else if finished {
        let s = if is_zh { str("完成 · ", done, " 次目标验证") } else { str("Done in ", done, " target passes") };
        set_u8_128(status_buf, s);
    } else if !st.playing {
        set_u8_128(status_buf, kui::tr(ui, "Paused", "已暂停"));
    } else if has_active {
        let r = st.rounds[done];
        let b = st.plan.beats[done];
        let ln = r.draft_count;
        let acc = min(r.accepted, ln);
        let s = if is_zh {
            if time < b.drafted { str("草稿模型提出 ", ln, " 个 token") }
            else if time < b.swept { str("目标模型一次验证 ", ln, " 个 token") }
            else { str("接受 ", acc, " / ", ln, " · 目标模型写入答案") }
        } else {
            if time < b.drafted { str("Draft model proposes ", ln, " tokens") }
            else if time < b.swept { str("Target checks all ", ln, " in one pass") }
            else if acc < ln { str(acc, " of ", ln, " accepted, target replaces the first miss") }
            else { str(acc, " of ", ln, " accepted, target adds the next token") }
        };
        set_u8_128(status_buf, s);
    } else {
        set_u8_128(status_buf, kui::tr(ui, "Ready to replay", "准备回放"));
    }

    // Header actions
    let play_lbl = if st.playing { kui::tr(ui, "Pause", "暂停") } else { kui::tr(ui, "Play", "播放") };
    var actions = kui_ui::div(ui).flex_none().flex_row().items_center().gap(8.0);
    if st.status == DecodeStatus.Failed && st.retry_enabled {
        let rlbl = kui::tr(ui, "Retry", "重试");
        actions = actions.child(
            kui::face(ui, "decode-retry", rlbl, 32.0, radius, kui::Tone.Surface)
                .px_pad(12.0).border_1().border_color(p.line).text(rlbl)
        );
    } else if ready {
        actions = actions
            .child(
                kui_ui::div(ui)
                    .id_u64(play_id)
                    .role(kgpui::Role.Button)
                    .aria_label(play_lbl)
                    .tab_index(0)
                    .size(32.0)
                    .flex_none()
                    .rounded_full()
                    .bg(p.panel)
                    .border_1()
                    .border_color(p.line)
                    .hover_bg(p.hover)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .child(kui::glyph_icon(ui, if st.playing { kui::Glyph.Pause } else { kui::Glyph.Play }, 14.0, p.secondary))
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(restart_id)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Restart", "重新开始"))
                    .tab_index(0)
                    .size(32.0)
                    .flex_none()
                    .rounded_full()
                    .bg(p.panel)
                    .border_1()
                    .border_color(p.line)
                    .hover_bg(p.hover)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .child(kui::glyph_icon(ui, kui::Glyph.Undo, 14.0, p.secondary))
            );
    }

    // Lane labels (Draft model / Target model)
    let dlbl = if st.draft_label.len > 0 { st.draft_label } else { kui::tr(ui, "Draft model", "草稿模型") };
    let tlbl = if st.target_label.len > 0 { st.target_label } else { kui::tr(ui, "Target model", "目标模型") };
    var lane_names = kui_ui::div(ui).flex_none().gap(if stacked_lanes { 18.0 } else { 8.0 });
    if stacked_lanes { lane_names = lane_names.w_full().flex_row().flex_wrap(); }
    else { lane_names = lane_names.w(120.0).flex_col(); }
    lane_names = lane_names
        .child(
            kui_ui::div(ui).flex_row().items_center().gap(8.0).min_h(32.0)
                .child(kui_ui::div(ui).size(7.0).flex_none().rounded_full().bg(colors.draft))
                .child(
                    kui_ui::div(ui).flex_col().gap(1.0)
                        .child(kui_ui::text_el(ui, dlbl).text_size(13.0).font_medium().text_color(p.ink).whitespace_nowrap())
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Small, fast", "小而快")).text_size(11.5).text_color(p.secondary).whitespace_nowrap())
                )
        )
        .child(
            kui_ui::div(ui).flex_row().items_center().gap(8.0).min_h(32.0)
                .child(kui_ui::div(ui).size(7.0).flex_none().rounded_full().bg(colors.target))
                .child(
                    kui_ui::div(ui).flex_col().gap(1.0)
                        .child(kui_ui::text_el(ui, tlbl).text_size(13.0).font_medium().text_color(p.ink).whitespace_nowrap())
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Large", "大型")).text_size(11.5).text_color(p.secondary).whitespace_nowrap())
                )
        );

    // Active round draft + verification columns with exact measured widths & animated lanes Slide
    let cur_beat = if has_active { st.plan.beats[done] } else { Beat { start: 0.0, drafted: 0.0, swept: 0.01, end: 0.01, .. } };
    let moment = Moment { time: time, round: cur_beat, reduced: rm };

    var col_widths: f32[..12] = [];
    if has_active && st.started {
        let r = st.rounds[done];
        let acc = min(r.accepted, r.draft_count);
        let cols = min(12, max(r.draft_count, acc + (if r.has_target { 1 } else { 0 })));
        var ci: i64 = 0;
        while ci < cols {
            var dw: f32 = 0.0;
            if ci < r.draft_count {
                let raw_lbl: const u8[:] = if is_zh { r.draft_zh[ci] } else { r.draft_en[ci] };
                dw = kui_ui::measure_text_width(trim_leading_space(raw_lbl), 14.0);
            }
            var tw: f32 = 0.0;
            if ci == acc && r.has_target {
                let raw_t: const u8[:] = if is_zh { r.target_zh } else { r.target_en };
                tw = kui_ui::measure_text_width(trim_leading_space(raw_t), 14.0) + 19.0;
            }
            col_widths.push(kui_ui::clampf(max(dw, tw) + 20.0, 44.0, line_w));
            ci += 1;
        }
    }
    let desired_lane_h = if col_widths.len > 0 { wrap_height(col_widths, line_w, 6.0, 72.0, 8.0) } else { 72.0 };
    if !st.lanes_sized {
        st.lanes_slide.reset(desired_lane_h);
        st.lanes_sized = true;
    } else {
        st.lanes_slide.duration(desired_lane_h, 0.40, rm);
    }
    let lh_raw, lh_anim = st.lanes_slide.value(rm);
    if lh_anim { ui.request_animation_frame(); }
    let lane_height = max(72.0, lh_raw);

    var lane_content = kui_ui::div(ui).relative().flex_1().w_full().min_w_0().h(lane_height).overflow_hidden();
    if has_active && st.started && col_widths.len > 0 {
        let r = st.rounds[done];
        let acc = min(r.accepted, r.draft_count);
        var col_row = kui_ui::div(ui).w_full().flex_row().flex_wrap().items_start().gap(6.0);
        var ci: i64 = 0;
        while ci < col_widths.len {
            let prop = moment_proposal(moment, ci, r.draft_count);
            let sw = moment_sweep(moment, ci, r.draft_count);
            let vis = if ci > acc { prop * (1.0 - sw * 0.68) } else { prop };
            let discarded = ci > acc && sw >= 1.0;
            let rejected = ci == acc && sw > 0.0 && ci < r.draft_count;
            let has_tgt = ci == acc && r.has_target;
            let sweep_col = if rejected { p.danger } else { colors.target };
            let tgt_rev = if has_tgt && ci == r.draft_count {
                kui_ui::clamp01((time - cur_beat.swept + 0.12) / 0.12)
            } else {
                sw
            };

            let src_top_id = kui_ui::eid_index(base, 500 + ci * 2);
            let src_bot_id = kui_ui::eid_index(base, 500 + ci * 2 + 1);

            var top_cell = kui_ui::div(ui).id_u64(src_top_id).w_full().h(32.0);
            if ci < r.draft_count {
                let raw_lbl: const u8[:] = if is_zh { r.draft_zh[ci] } else { r.draft_en[ci] };
                let lbl = trim_leading_space(raw_lbl);
                var inner_lbl = kui_ui::div(ui)
                    .relative()
                    .child(kui_ui::text_el(ui, lbl).text_size(14.0).text_color(p.ink).whitespace_nowrap());
                if rejected {
                    inner_lbl = inner_lbl.child(
                        kui_ui::div(ui).absolute().left(0.0).top(9.0).w_pct(sw).h(1.0).bg(p.danger)
                    );
                }
                top_cell = kui_ui::div(ui)
                    .id_u64(src_top_id)
                    .relative()
                    .left(if rm { 0.0 } else { -4.0 * (1.0 - prop) })
                    .w_full()
                    .h(32.0)
                    .px_pad(10.0)
                    .rounded(radius)
                    .bg(p.stage)
                    .opacity(kui_ui::clamp01(vis))
                    .overflow_hidden()
                    .flex_row()
                    .items_center()
                    .child(inner_lbl);
            }

            var bot_cell = kui_ui::div(ui)
                .id_u64(src_bot_id)
                .relative()
                .w_full()
                .h(32.0)
                .px_pad(8.0)
                .rounded(radius)
                .bg(p.panel)
                .border_1()
                .border_color(p.line)
                .overflow_hidden()
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .top(0.0)
                        .bottom(0.0)
                        .left(0.0)
                        .w_pct(sw)
                        .bg(p.panel.blend(sweep_col.opacity(if discarded { 0.05 } else { 0.14 })))
                );
            if !discarded && rejected {
                bot_cell = bot_cell.child(kui::glyph_icon(ui, kui::Glyph.Close, 13.0, p.danger.opacity(sw)));
            } else if !discarded && ci < acc && sw > 0.01 {
                bot_cell = bot_cell.child(kui::glyph_icon(ui, kui::Glyph.Check, 13.0, colors.target.opacity(sw)));
            }
            if has_tgt {
                let raw_t: const u8[:] = if is_zh { r.target_zh } else { r.target_en };
                let t_lbl = trim_leading_space(raw_t);
                bot_cell = bot_cell.child(
                    kui_ui::text_el(ui, t_lbl).text_size(14.0).font_medium().text_color(colors.target).opacity(kui_ui::clamp01(tgt_rev)).whitespace_nowrap()
                );
            }

            col_row = col_row.child(
                kui_ui::div(ui)
                    .w(col_widths[ci])
                    .flex_none()
                    .flex_col()
                    .gap(6.0)
                    .child(top_cell)
                    .child(bot_cell)
            );
            ci += 1;
        }
        lane_content = lane_content.child(col_row);
    } else {
        let l1 = if finished {
            if is_zh { str("草拟 ", totals.drafted, " 个，接受 ", totals.accepted, " 个") }
            else { str(totals.drafted, " tokens drafted, ", totals.accepted, " accepted") }
        } else { str("–") };
        let l2 = if finished {
            if is_zh { str(totals.passes, " 次验证写入 ", totals.tokens, " 个 token") }
            else { str(totals.passes, " passes for ", totals.tokens, " tokens") }
        } else { str("–") };
        lane_content = lane_content.flex_col().gap(8.0)
            .child(kui_ui::div(ui).h(32.0).flex_row().items_center().child(kui_ui::text_el(ui, l1).text_size(14.0).text_color(p.secondary)))
            .child(kui_ui::div(ui).h(32.0).flex_row().items_center().child(kui_ui::text_el(ui, l2).text_size(14.0).text_color(p.secondary)));
    }

    // Speculative output strip grouped by `Plan.words` so punctuation never wraps alone!
    var spec_tokens_row = kui_ui::div(ui)
        .id("decode-output")
        .role(kgpui::Role.Label)
        .aria_label(kui::tr(ui, "Speculative output", "推测解码输出"))
        .w_full().min_w_0().flex_row().flex_wrap().items_center();

    var wi: i64 = 0;
    while wi < st.plan.words.len {
        let wr = st.plan.words[wi];
        var word_box = kui_ui::div(ui).flex_none().flex_row().items_center();
        var ti = wr.start;
        while ti < wr.end {
            let tok = st.plan.tokens[ti];
            let land = moment_landing(moment, tok.start);
            let op = if rm { land } else { kui_ui::clamp01((land - 0.82) / 0.18) };
            let txt: const u8[:] = if is_zh { tok.text_zh } else { tok.text_en };
            let ucol = if tok.draft { colors.draft } else { colors.target };
            let has_sp = txt.len > 0 && txt[0] == ' ';
            let dest_id = kui_ui::eid_index(base, 700 + ti);
            word_box = word_box.child(
                kui_ui::div(ui)
                    .id_u64(dest_id)
                    .relative()
                    .flex_none()
                    .opacity(op)
                    .child(kui_ui::text_el(ui, txt).text_size(14.0).line_height(25.0).text_color(p.ink).whitespace_nowrap())
                    .child(
                        kui_ui::div(ui)
                            .absolute()
                            .left(if has_sp { 3.0 } else { 0.0 })
                            .right(0.0)
                            .bottom(1.0)
                            .h(1.0)
                            .bg(ucol.opacity(0.68 * op))
                    )
            );
            ti += 1;
        }
        spec_tokens_row = spec_tokens_row.child(word_box);
        wi += 1;
    }

    let out_name = if st.compare { kui::tr(ui, "Speculative", "推测解码") } else { kui::tr(ui, "Output", "输出") };
    let pass_lbl = if is_zh { str(done, " 次验证") } else if done == 1 { str("1 pass") } else { str(done, " passes") };

    var out_block = kui_ui::div(ui)
        .w_full()
        .pt(if narrow { 16.0 } else { 20.0 })
        .border_t_1()
        .border_color(p.line)
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .when(narrow) { it.flex_col().gap(4.0) }
                .when(!narrow) { it.gap(16.0) }
                .items_start()
                .child(
                    kui_ui::div(ui)
                        .flex_none()
                        .w(if narrow { 0.0 } else { 120.0 })
                        .when(narrow) { it.w_full().flex_row().justify_between() }
                        .when(!narrow) { it.flex_col().gap(2.0) }
                        .child(kui_ui::text_el(ui, out_name).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
                        .child(kui_ui::text_el(ui, pass_lbl).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
                )
                .child(kui_ui::div(ui).flex_1().min_w_0().child(spec_tokens_row))
        );

    // Optional "Target only" comparison baseline (animated exact measured height over 0.4s, no opacity fade)
    var word_widths: f32[..48] = [];
    wi = 0;
    while wi < st.plan.words.len {
        let wr = st.plan.words[wi];
        var ww: f32 = 0.0;
        var ti = wr.start;
        while ti < wr.end {
            let txt: const u8[:] = if is_zh { st.plan.tokens[ti].text_zh } else { st.plan.tokens[ti].text_en };
            ww += kui_ui::measure_text_width(txt, 14.0);
            ti += 1;
        }
        word_widths.push(ww);
        wi += 1;
    }
    let cmp_target_h = max(38.0, wrap_height(word_widths, line_w, 0.0, 25.0, 0.0)) + (if narrow { 28.0 } else { 4.0 }) + 12.0;
    st.compare_height.duration(if st.compare { cmp_target_h } else { 0.0 }, 0.40, rm);
    let cmp_h, cmp_anim = st.compare_height.value(rm);
    if cmp_anim { ui.request_animation_frame(); }
    if cmp_h > 0.5 || st.compare {
        var base_row = kui_ui::div(ui)
            .id("decode-baseline")
            .role(kgpui::Role.Label)
            .aria_label(kui::tr(ui, "Target only output", "仅目标模型输出"))
            .w_full().min_w_0().flex_row().flex_wrap().items_center();
        wi = 0;
        while wi < st.plan.words.len {
            let wr = st.plan.words[wi];
            var word_box = kui_ui::div(ui).flex_none().flex_row().items_center();
            var ti = wr.start;
            while ti < wr.end {
                let tok = st.plan.tokens[ti];
                let txt: const u8[:] = if is_zh { tok.text_zh } else { tok.text_en };
                let vis = ti < baseline;
                let has_sp = txt.len > 0 && txt[0] == ' ';
                word_box = word_box.child(
                    kui_ui::div(ui)
                        .relative()
                        .flex_none()
                        .opacity(if vis { 1.0 } else { 0.0 })
                        .child(kui_ui::text_el(ui, txt).text_size(14.0).line_height(25.0).text_color(p.ink).whitespace_nowrap())
                        .child(
                            kui_ui::div(ui)
                                .absolute()
                                .left(if has_sp { 3.0 } else { 0.0 })
                                .right(0.0)
                                .bottom(1.0)
                                .h(1.0)
                                .bg(colors.target.opacity(if vis { 0.68 } else { 0.0 }))
                        )
                );
                ti += 1;
            }
            base_row = base_row.child(word_box);
            wi += 1;
        }
        let b_pass = if is_zh { str(baseline, " 次验证") } else if baseline == 1 { str("1 pass") } else { str(baseline, " passes") };
        out_block = out_block.child(
            kui_ui::div(ui)
                .w_full()
                .h(max(0.0, cmp_h))
                .pt(12.0)
                .overflow_hidden()
                .flex_row()
                .when(narrow) { it.flex_col().gap(4.0) }
                .when(!narrow) { it.gap(16.0) }
                .items_start()
                .child(
                    kui_ui::div(ui)
                        .flex_none()
                        .w(if narrow { 0.0 } else { 120.0 })
                        .when(narrow) { it.w_full().flex_row().justify_between() }
                        .when(!narrow) { it.flex_col().gap(2.0) }
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Target only", "仅目标模型")).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
                        .child(kui_ui::text_el(ui, b_pass).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
                )
                .child(kui_ui::div(ui).flex_1().min_w_0().child(base_row))
        );
    }

    // 3 Stats counters powered by AnimatedCounter!
    let stat_sz: f32 = if narrow { 20.0 } else { 22.0 };
    kui_animated_counter::set_wheel_size(st.stat_speedup, stat_sz);
    kui_animated_counter::set_wheel_size(st.stat_accept, stat_sz);
    kui_animated_counter::set_wheel_size(st.stat_tpp, stat_sz);
    kui_animated_counter::set_value(st.stat_speedup, if totals.passes > 0 { totals.speedup as f64 } else { 0.0 });
    kui_animated_counter::set_value(st.stat_accept, if totals.drafted > 0 { (totals.acceptance * 100.0) as f64 } else { 0.0 });
    kui_animated_counter::set_value(st.stat_tpp, if totals.passes > 0 { totals.tokens_per_pass as f64 } else { 0.0 });

    let sp_view = if totals.passes > 0 {
        kui_animated_counter::render(st.stat_speedup, ui)
    } else {
        kui_ui::text_el(ui, "–").text_size(stat_sz).font_medium().text_color(p.ink)
    };
    let ac_view = if totals.drafted > 0 {
        kui_animated_counter::render(st.stat_accept, ui)
    } else {
        kui_ui::text_el(ui, "–").text_size(stat_sz).font_medium().text_color(p.ink)
    };
    let tp_view = if totals.passes > 0 {
        kui_animated_counter::render(st.stat_tpp, ui)
    } else {
        kui_ui::text_el(ui, "–").text_size(stat_sz).font_medium().text_color(p.ink)
    };

    let stats_row = kui_ui::div(ui)
        .id("decode-stat")
        .role(kgpui::Role.Label)
        .aria_label(kui::tr(ui, "Decoding performance metrics", "解码性能指标"))
        .w_full()
        .flex_row()
        .items_start()
        .gap(14.0)
        .child(
            kui_ui::div(ui).flex_1().min_w_0().flex_col().gap(2.0)
                .child(sp_view)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Faster", "加速比")).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui).flex_1().min_w_0().flex_col().gap(2.0)
                .child(ac_view)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Drafts accepted", "草稿接受率")).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui).flex_1().min_w_0().flex_col().gap(2.0)
                .child(tp_view)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Tokens per pass", "每次验证词元")).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
        );

    // Draft length slider (2..8, max_w 320, h 6 track, 22px thumb)
    let dl_frac = kui_ui::clamp01((st.draft_length - 2) / 6.0);
    let dl_lbl = str(kui::tr(ui, "Draft length", "草稿长度"), ": ", st.draft_length, " ", kui::tr(ui, "tokens", "个 token"));
    let track_w_m = ui.bounds_of(slider_track_id).size.width;
    let track_w = if track_w_m > 40.0 { track_w_m } else { min(320.0, max(120.0, inner_w)) };
    let thumb_x = dl_frac * max(0.0, track_w - 22.0);
    let dl_slider = kui_ui::div(ui)
        .w_full()
        .max_w(320.0)
        .flex_col()
        .gap(6.0)
        .child(kui_ui::text_el(ui, dl_lbl).text_size(13.0).text_color(p.secondary).whitespace_nowrap())
        .child(
            kui_ui::div(ui)
                .id_u64(slider_track_id)
                .relative()
                .w_full()
                .h(28.0)
                .flex_row()
                .items_center()
                .cursor_pointer()
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .h(6.0)
                        .rounded_full()
                        .bg(p.stage)
                        .overflow_hidden()
                        .child(kui_ui::div(ui).h_full().w_pct(dl_frac).rounded_full().bg(p.bright))
                )
                .child(
                    kui_ui::div(ui)
                        .id_u64(slider_thumb_id)
                        .role(kgpui::Role.Slider)
                        .aria_label(kui::tr(ui, "Draft length", "草稿长度"))
                        .aria_value(dl_lbl)
                        .aria_numeric_value(st.draft_length)
                        .aria_min_numeric_value(2.0)
                        .aria_max_numeric_value(8.0)
                        .aria_numeric_value_step(1.0)
                        .tab_index(if ready && !st.recorded { 0 } else { -1 })
                        .focus_ring(p.focus)
                        .absolute()
                        .top(3.0)
                        .left(thumb_x)
                        .size(22.0)
                        .rounded_full()
                        .border_1()
                        .border_color(p.line)
                        .bg(p.panel)
                        .shadow_sm()
                        .cursor_pointer()
                )
        );

    // Compare switch (h 44, track 42x24, knob top 3 left 3+18*k, 14px)
    st.compare_knob.duration(if st.compare { 1.0 } else { 0.0 }, 0.30, rm);
    let k_raw, k_anim = st.compare_knob.value(rm);
    if k_anim { ui.request_animation_frame(); }
    let knob = kui_ui::clamp01(k_raw);
    let cmp_lbl = kui::tr(ui, "Compare without speculation", "对照仅目标模型");

    let compare_switch = kui_ui::div(ui)
        .id_u64(compare_id)
        .role(kgpui::Role.Switch)
        .aria_label(cmp_lbl)
        .aria_toggled(if st.compare { kgpui::Toggled.True } else { kgpui::Toggled.False })
        .tab_index(if ready { 0 } else { -1 })
        .checked(st.compare)
        .h(44.0)
        .flex_row()
        .items_center()
        .gap(12.0)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(
            kui_ui::div(ui)
                .relative()
                .w(42.0)
                .h(24.0)
                .flex_none()
                .rounded_full()
                .bg(p.hover.blend(p.bright.opacity(knob)))
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(3.0 + 18.0 * knob)
                        .top(3.0)
                        .size(18.0)
                        .rounded_full()
                        .bg(kgpui::white())
                        .shadow_sm()
                )
        )
        .child(kui_ui::text_el(ui, cmp_lbl).text_size(14.0).text_color(p.ink).whitespace_nowrap());

    var controls_inner = kui_ui::div(ui).w_full().flex_col().gap(8.0);
    if !st.recorded {
        controls_inner = controls_inner.child(dl_slider);
    }
    controls_inner = controls_inner.child(compare_switch);

    let controls_block = kui_ui::div(ui)
        .w_full()
        .pt(14.0)
        .border_t_1()
        .border_color(p.line)
        .flex_col()
        .gap(12.0)
        .child(stats_row)
        .child(controls_inner);

    var lanes_row = kui_ui::div(ui).w_full().items_start().min_w_0();
    if stacked_lanes { lanes_row = lanes_row.flex_col().gap(10.0); } else { lanes_row = lanes_row.flex_row().gap(16.0); }
    lanes_row = lanes_row.child(lane_names).child(lane_content);

    let title_lbl = if st.title_text.len > 0 { st.title_text } else { kui::tr(ui, "Speculative decoding", "推测解码") };

    var card = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title_lbl)
        .relative()
        .w_full()
        .max_w(720.0)
        .p(pad_px)
        .rounded(radius)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .gap(14.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_start()
                .justify_between()
                .gap(12.0)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_col()
                        .gap(3.0)
                        .child(kui_ui::text_el(ui, title_lbl).text_size(16.0).font_medium().text_color(p.ink))
                        .child(kui_ui::text_el(ui, status_buf).text_size(13.0).text_color(if st.status == DecodeStatus.Failed { p.danger } else { p.secondary.opacity(status_shimmer) }))
                )
                .child(actions)
        )
        .child(lanes_row)
        .child(out_block)
        .child(controls_block)
        .child(
            kui_ui::div(ui)
                .id("decode-announcement")
                .role(kgpui::Role.Status)
                .aria_label(status_buf)
                .size(0.0)
        );

    // Flying token overlay (0.26s critically damped flight from source cell to output token bounds)
    if !rm && ready && has_active && st.started {
        let root_b = ui.bounds_of(base);
        var ti: i64 = 0;
        while ti < st.plan.tokens.len {
            let tok = st.plan.tokens[ti];
            let dt_f = time - tok.start;
            if dt_f > 0.0 && dt_f < FLIGHT && tok.round_idx == done {
                let src_id = kui_ui::eid_index(base, 500 + tok.slot_idx * 2 + (if tok.draft { 0 } else { 1 }));
                let dst_id = kui_ui::eid_index(base, 700 + ti);
                let sb = ui.bounds_of(src_id);
                let db = ui.bounds_of(dst_id);
                if sb.size.width > 1.0 && db.size.width > 1.0 && root_b.size.width > 1.0 {
                    let u = flight_curve(dt_f / FLIGHT);
                    let fx = (sb.origin.x - root_b.origin.x) + (db.origin.x - sb.origin.x) * u;
                    let fy = (sb.origin.y - root_b.origin.y) + (db.origin.y - sb.origin.y) * u;
                    let txt: const u8[:] = if is_zh { tok.text_zh } else { tok.text_en };
                    let col = if tok.draft { colors.draft } else { colors.target };
                    card = card.child(
                        kui_ui::div(ui)
                            .absolute()
                            .left(fx)
                            .top(fy)
                            .opacity(1.0 - max(0.0, (dt_f / FLIGHT - 0.80) / 0.20))
                            .child(kui_ui::text_el(ui, trim_leading_space(txt)).text_size(14.0).font_medium().text_color(col).whitespace_nowrap())
                    );
                }
            }
            ti += 1;
        }
    }

    kui_ui::div(ui)
        .w_full()
        .p(12.0)
        .flex_col()
        .items_center()
        .justify_center()
        .child(card)
}

var g_slot0: SpeculativeDecoding = SpeculativeDecoding { .. };
var g_slot1: SpeculativeDecoding = SpeculativeDecoding { .. };
var g_slot2: SpeculativeDecoding = SpeculativeDecoding { .. };
var g_slot3: SpeculativeDecoding = SpeculativeDecoding { .. };
var g_slot4: SpeculativeDecoding = SpeculativeDecoding { .. };
var g_slot5: SpeculativeDecoding = SpeculativeDecoding { .. };
var g_slot6: SpeculativeDecoding = SpeculativeDecoding { .. };
var g_slot7: SpeculativeDecoding = SpeculativeDecoding { .. };

fn demo_slot_ref(slot: i64) -> SpeculativeDecoding& {
    if slot == 1 { return g_slot1; }
    if slot == 2 { return g_slot2; }
    if slot == 3 { return g_slot3; }
    if slot == 4 { return g_slot4; }
    if slot == 5 { return g_slot5; }
    if slot == 6 { return g_slot6; }
    if slot == 7 { return g_slot7; }
    g_slot0
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 8 { ui.preview_slot } else { 0 };
    let st .= demo_slot_ref(slot_idx);
    if kui_ui::begin_demo(ui, "speculative-decoding", true) || !st.initialized {
        st.initialized = false;
        init_spec(st);
    }
    render(st, ui)
}
