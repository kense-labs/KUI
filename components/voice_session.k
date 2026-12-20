// VoiceSession — Live bidirectional voice call card with dual PathBuilder waveforms,
// measured turn-taking silence pause meter, floating inverted-contrast tooltip,
// floating call settings menu, word-by-word live transcript, stacked 5-stage
// Endpoint + STT + LLM + TTS + Network latency breakdown vs target budget line,
// and tactile Pause / Barge in controls.
//
// 1:1 source-level, visual, layout, motion, keyboard, responsive, ARIA, and
// interaction pure-K port of upstream KUI:
//   - registry/src/components/voice_session.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs ("voice-session")

namespace kui_voice_session;

import std;
import math;
import kgpui;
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
import primitives.control;
import primitives.family;
import primitives.pro_icons;
import components.pro_chrome;

// --- Constants & Capacity Limits ---

const WAVE_BINS: i64 = 52;
const MAX_TURNS: i64 = 32;
const MAX_EVENTS: i64 = 32;

const CARD_MAX_W: f32 = 480.0;
const COMPACT_BP: f32 = 400.0;
const DEFAULT_WIDTH: f32 = 500.0;
const SETTINGS_MENU_W: f32 = 210.0;
const PAUSE_TIP_W: f32 = 186.0;
const WAVE_LANE_H: f32 = 86.0;
const SAMPLE_TICK_SECS: f32 = 0.09;
const MAX_FRAME_DT_SECS: f32 = 0.10;
const TOAST_LIFETIME_SECS: f64 = 2.60;

const GAUGE_STAT_SVG: const u8[:] = "<path d=\"M3.5 15a8.5 8.5 0 1 1 17 0M12 15l3.5-4.5M12 16a1 1 0 1 0 0-2 1 1 0 0 0 0 2Z\" stroke=\"currentColor\" stroke-width=\"1.75\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:voice_session:slot0",  "demo:voice_session:slot1",
    "demo:voice_session:slot2",  "demo:voice_session:slot3",
    "demo:voice_session:slot4",  "demo:voice_session:slot5",
    "demo:voice_session:slot6",  "demo:voice_session:slot7",
    "demo:voice_session:slot8",  "demo:voice_session:slot9",
    "demo:voice_session:slot10", "demo:voice_session:slot11",
    "demo:voice_session:slot12", "demo:voice_session:slot13",
    "demo:voice_session:slot14", "demo:voice_session:slot15",
];

// --- ElementId Helpers (matching `pro_eid(&self.id, ...)` in voice_session.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "voice-session" })
}

fn card_eid(base: u64) -> u64 { eid_key(base, "vsn-card") }
fn settings_btn_eid(base: u64) -> u64 { eid_key(base, "vsn-settings-btn") }
fn settings_pres_eid(base: u64) -> u64 { eid_key(base, "vsn-settings-pres") }
fn settings_panel_eid(base: u64) -> u64 { eid_key(base, "vsn-settings-panel") }
fn opt_transcript_eid(base: u64) -> u64 { eid_key(base, "vsn-opt-transcript") }
fn opt_noise_eid(base: u64) -> u64 { eid_key(base, "vsn-opt-noise") }
fn opt_record_eid(base: u64) -> u64 { eid_key(base, "vsn-opt-record") }
fn opt_b600_eid(base: u64) -> u64 { eid_key(base, "vsn-opt-b600") }
fn opt_b800_eid(base: u64) -> u64 { eid_key(base, "vsn-opt-b800") }
fn chk_transcript_eid(base: u64) -> u64 { eid_key(base, "vsn-chk-transcript") }
fn chk_noise_eid(base: u64) -> u64 { eid_key(base, "vsn-chk-noise") }
fn chk_record_eid(base: u64) -> u64 { eid_key(base, "vsn-chk-record") }
fn chk_b600_eid(base: u64) -> u64 { eid_key(base, "vsn-chk-b600") }
fn chk_b800_eid(base: u64) -> u64 { eid_key(base, "vsn-chk-b800") }
fn status_swap_eid(base: u64) -> u64 { eid_key(base, "vsn-status-swap") }
fn tr_fold_eid(base: u64) -> u64 { eid_key(base, "vsn-tr-fold") }
fn tr_fold_phase_eid(base: u64) -> u64 { eid_key(base, "vsn-tr-fold-phase") }
fn wave_track_eid(base: u64) -> u64 { eid_key(base, "vsn-wave-track") }
fn pause_pill_eid(base: u64) -> u64 { eid_key(base, "vsn-pause-pill") }
fn pause_ms_eid(base: u64) -> u64 { eid_key(base, "vsn-pause-ms") }
fn pause_tip_pres_eid(base: u64) -> u64 { eid_key(base, "vsn-pause-tip-pres") }
fn pause_tip_panel_eid(base: u64) -> u64 { eid_key(base, "vsn-pause-tip-panel") }
fn big_ms_eid(base: u64) -> u64 { eid_key(base, "vsn-big-ms") }
fn bud_badge_swap_eid(base: u64) -> u64 { eid_key(base, "vsn-bud-badge-swap") }
fn stacked_bar_eid(base: u64) -> u64 { eid_key(base, "vsn-stacked-bar") }
fn bud_x_eid(base: u64) -> u64 { eid_key(base, "vsn-bud-x") }
fn budget_line_eid(base: u64) -> u64 { eid_key(base, "vsn-bud-line") }
fn p50_ms_eid(base: u64) -> u64 { eid_key(base, "vsn-p50-ms") }
fn pause_btn_eid(base: u64) -> u64 { eid_key(base, "vsn-pause-btn") }
fn pause_btn_lbl_eid(base: u64) -> u64 { eid_key(base, "vsn-pause-btn-lbl") }
fn barge_btn_eid(base: u64) -> u64 { eid_key(base, "vsn-barge-btn") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "vsn-toast") }
fn lane_labels_eid(base: u64) -> u64 { eid_key(base, "vsn-lane-labels") }

fn seg_spring_eid(base: u64, si: i64) -> u64 {
    kui_ui::eid_index(eid_key(base, "vsn-seg"), si)
}

fn seg_bar_eid(base: u64, si: i64) -> u64 {
    kui_ui::eid_index(eid_key(base, "vsn-seg-el"), si)
}

fn leg_eid(base: u64, li: i64) -> u64 {
    kui_ui::eid_index(eid_key(base, "vsn-leg"), li)
}

fn leg_ms_eid(base: u64, li: i64) -> u64 {
    kui_ui::eid_index(eid_key(base, "vsn-leg-ms"), li)
}

fn leg_bar_eid(base: u64, li: i64) -> u64 {
    kui_ui::eid_index(eid_key(base, "vsn-leg-bar"), li)
}

// --- UTF-8 Safe Bounded Buffers, Formatting, Shadows & Alignment Helpers ---

fn utf8_clip(src: const u8[:], cap: i64) -> i64 {
    var n = min(src.len, cap);
    while n > 0 && n < src.len && (src[n] & 0xc0) == 0x80 {
        n -= 1;
    }
    n
}

fn buf48(src: const u8[:]) -> u8[..48] {
    var out: u8[..48] = [];
    let n = utf8_clip(src, 48);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf64(src: const u8[:]) -> u8[..64] {
    var out: u8[..64] = [];
    let n = utf8_clip(src, 64);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf96(src: const u8[:]) -> u8[..96] {
    var out: u8[..96] = [];
    let n = utf8_clip(src, 96);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf128(src: const u8[:]) -> u8[..128] {
    var out: u8[..128] = [];
    let n = utf8_clip(src, 128);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf256(src: const u8[:]) -> u8[..256] {
    var out: u8[..256] = [];
    let n = utf8_clip(src, 256);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn ascii_eq_ci(lhs: const u8[:], rhs: const u8[:]) -> bool {
    if lhs.len != rhs.len { return false; }
    var idx: i64 = 0;
    while idx < lhs.len {
        var a = lhs[idx];
        var b = rhs[idx];
        if a >= 'A' && a <= 'Z' { a += 32; }
        if b >= 'A' && b <= 'Z' { b += 32; }
        if a != b { return false; }
        idx += 1;
    }
    true
}

fn is_ascii_ws(ch: u8) -> bool {
    ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' || ch == 11 || ch == 12
}

fn count_words(src: const u8[:]) -> i64 {
    var count: i64 = 0;
    var in_word = false;
    var idx: i64 = 0;
    while idx < src.len {
        if is_ascii_ws(src[idx]) {
            in_word = false;
        } else if !in_word {
            in_word = true;
            count += 1;
        }
        idx += 1;
    }
    count
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn tr_zh(zh: bool, en: const u8[:], zh_s: const u8[:]) -> const u8[:] {
    if zh { zh_s } else { en }
}

fn key_is_escape(kn: const u8[:]) -> bool {
    kn == "Escape" || kn == "escape"
}

fn frac_f32(val: f32) -> f32 {
    let fl = floor(val as f64) as f32;
    val - fl
}

fn el_items_baseline(el: kui_ui::El) -> kui_ui::El {
    el.ui.nodes[el.idx].style.align_items = kui_ui::Align.Baseline;
    el
}

// Card elevation shadow matching `pro_card_shadow(p.dark)` in `pro_chrome.rs`.
fn vsn_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.045), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// Subtle pill shadow matching GPUI `shadow_xs()` on `pause_badge`.
fn vsn_shadow_xs(dark: bool) -> kgpui::BoxShadow {
    kgpui::BoxShadow {
        offset: kgpui::Point { x: 0.0, y: 1.0 },
        blur_radius: 2.0,
        spread_radius: 0.0,
        ink: kgpui::gray(0),
        opacity: if dark { 0.24 } else { 0.05 },
        inset: false,
    }
}

fn fmt_int_into(out: u8[..128]&, val: i64) {
    let clamped = max(0, val);
    if clamped == 0 {
        out.push('0');
        return;
    }
    var digits: u8[..24] = [];
    var cur = clamped;
    while cur > 0 {
        digits.push(('0' + (cur % 10)) as u8);
        cur /= 10;
    }
    var idx = digits.len - 1;
    while idx >= 0 {
        if out.len < 128 { out.push(digits[idx]); }
        idx -= 1;
    }
}

fn fmt_int_32(val: i64) -> u8[..32] {
    var out: u8[..32] = [];
    let clamped = max(0, val);
    if clamped == 0 {
        out.push('0');
        return out;
    }
    var digits: u8[..24] = [];
    var cur = clamped;
    while cur > 0 {
        digits.push(('0' + (cur % 10)) as u8);
        cur /= 10;
    }
    var idx = digits.len - 1;
    while idx >= 0 {
        out.push(digits[idx]);
        idx -= 1;
    }
    out
}

fn fmt_clock(total_s: i64) -> u8[..16] {
    let clamped = max(0, total_s);
    let mins = clamped / 60;
    let secs = clamped % 60;
    var out: u8[..16] = [];
    if mins >= 100 {
        let ms_txt = fmt_int_32(mins);
        out.append(ms_txt);
    } else {
        out.push(('0' + ((mins / 10) % 10)) as u8);
        out.push(('0' + (mins % 10)) as u8);
    }
    out.push(':');
    out.push(('0' + ((secs / 10) % 10)) as u8);
    out.push(('0' + (secs % 10)) as u8);
    out
}

fn fmt_prefix_num_suffix(prefix: const u8[:], val: i64, suffix: const u8[:]) -> u8[..64] {
    var out: u8[..64] = [];
    let p_len = utf8_clip(prefix, 24);
    if p_len > 0 { out.append(prefix[0..p_len]); }
    let n_txt = fmt_int_32(val);
    out.append(n_txt);
    let rem = 64 - out.len;
    let s_len = utf8_clip(suffix, rem);
    if s_len > 0 { out.append(suffix[0..s_len]); }
    out
}

fn fmt_root_aria(agent_name: const u8[:]) -> u8[..96] {
    var out: u8[..96] = [];
    out.append("Voice call with ");
    let n = utf8_clip(agent_name, 76);
    if n > 0 { out.append(agent_name[0..n]); }
    out
}

fn fmt_pause_aria(total_ms: i64, lat: VoiceLatencyBreakdown) -> u8[..128] {
    var out: u8[..128] = [];
    out.append("Silence pause ");
    fmt_int_into(out, total_ms);
    out.append(" ms: STT ");
    fmt_int_into(out, lat.stt_ms);
    out.append(" ms, LLM ");
    fmt_int_into(out, lat.llm_ms);
    out.append(" ms, TTS ");
    fmt_int_into(out, lat.tts_ms);
    out.append(" ms");
    out
}

fn fmt_tip_breakdown(lat: VoiceLatencyBreakdown) -> u8[..48] {
    var out: u8[..48] = [];
    out.append(fmt_int_32(lat.stt_ms));
    out.append("+ ");
    out.append(fmt_int_32(lat.llm_ms));
    out.append("+ ");
    out.append(fmt_int_32(lat.tts_ms));
    out.append(" ms");
    out
}

fn fmt_v2v_subtitle(budget_ms: i64, zh: bool) -> u8[..64] {
    var out: u8[..64] = [];
    out.append(tr_zh(zh, "voice to voice", "端到端延迟"));
    out.append(" (");
    out.append(fmt_int_32(budget_ms));
    out.append(" ms ");
    out.append(tr_zh(zh, "budget", "预算"));
    out.push(')');
    out
}

fn fmt_budget_badge(diff_ms: i64, over_budget: bool, zh: bool) -> u8[..48] {
    var out: u8[..48] = [];
    out.append(fmt_int_32(diff_ms));
    out.append(" ms ");
    out.append(if over_budget { tr_zh(zh, "over", "超预算") } else { tr_zh(zh, "under", "低于预算") });
    out
}

// --- Public Data Types, Enums & Builders (1:1 Rust Parity) ---

// Live call phase in `VoiceSession`.
enum VoiceCallStatus {
    // Establishing audio transport.
    Connecting,
    // Person is speaking / microphone open.
    Listening,
    // Person finished speaking; measuring silence gap while STT + LLM + TTS prepare audio.
    Thinking,
    // Agent is actively speaking back word by word (default).
    Speaking,
    // Call ended.
    Ended,
}

fn default_status() -> VoiceCallStatus {
    VoiceCallStatus.Speaking
}

// Speaker role for a `VoiceTurn`.
enum VoiceSpeaker {
    // Human caller ("Maya" / "You").
    Person,
    // AI voice agent ("Atlas").
    Agent,
}

// Five-stage voice-to-voice latency breakdown in milliseconds (Endpoint + STT + LLM + TTS + Network).
struct VoiceLatencyBreakdown {
    endpoint_ms: i64 = 175,
    stt_ms: i64 = 70,
    llm_ms: i64 = 220,
    tts_ms: i64 = 115,
    network_ms: i64 = 45,
}

fn default_latency() -> VoiceLatencyBreakdown {
    VoiceLatencyBreakdown {
        endpoint_ms: 175,
        stt_ms: 70,
        llm_ms: 220,
        tts_ms: 115,
        network_ms: 45,
    }
}

fn latency_new(
    endpoint_ms: i64,
    stt_ms: i64,
    llm_ms: i64,
    tts_ms: i64,
    network_ms: i64,
) -> VoiceLatencyBreakdown {
    VoiceLatencyBreakdown {
        endpoint_ms: max(0, endpoint_ms),
        stt_ms: max(0, stt_ms),
        llm_ms: max(0, llm_ms),
        tts_ms: max(0, tts_ms),
        network_ms: max(0, network_ms),
    }
}

fn new(
    endpoint_ms: i64,
    stt_ms: i64,
    llm_ms: i64,
    tts_ms: i64,
    network_ms: i64,
) -> VoiceLatencyBreakdown {
    latency_new(endpoint_ms, stt_ms, llm_ms, tts_ms, network_ms)
}

fn total_ms(lat: VoiceLatencyBreakdown) -> i64 {
    lat.endpoint_ms + lat.stt_ms + lat.llm_ms + lat.tts_ms + lat.network_ms
}

fn as_array(lat: VoiceLatencyBreakdown) -> i64[5] {
    [
        lat.endpoint_ms,
        lat.stt_ms,
        lat.llm_ms,
        lat.tts_ms,
        lat.network_ms,
    ]
}

// Spoken turn in a `VoiceSession` exchange.
struct VoiceTurn {
    id: u8[..48] = [],
    speaker: VoiceSpeaker = VoiceSpeaker.Person,
    text: u8[..256] = [],
    has_spoken_words: bool = false,
    spoken_words: i64 = 0,
    interrupted: bool = false,
    has_latency: bool = false,
    latency: VoiceLatencyBreakdown = VoiceLatencyBreakdown {},
}

fn turn_new(id: const u8[:], speaker: VoiceSpeaker, text: const u8[:]) -> VoiceTurn {
    VoiceTurn {
        id: buf48(id),
        speaker: speaker,
        text: buf256(text),
        has_spoken_words: false,
        spoken_words: 0,
        interrupted: false,
        has_latency: false,
        latency: default_latency(),
    }
}

fn new(id: const u8[:], speaker: VoiceSpeaker, text: const u8[:]) -> VoiceTurn {
    turn_new(id, speaker, text)
}

fn with_latency(turn: VoiceTurn, latency: VoiceLatencyBreakdown) -> VoiceTurn {
    var out = turn;
    out.has_latency = true;
    out.latency = latency;
    out
}

fn with_spoken_words(turn: VoiceTurn, count: i64) -> VoiceTurn {
    var out = turn;
    out.has_spoken_words = true;
    out.spoken_words = max(0, count);
    out
}

// Agent identity on `VoiceSession`.
struct VoiceAgentSpec {
    id: u8[..48] = [],
    name: u8[..64] = [],
}

fn agent_spec_new(id: const u8[:], name: const u8[:]) -> VoiceAgentSpec {
    VoiceAgentSpec {
        id: buf48(id),
        name: buf64(name),
    }
}

fn new(id: const u8[:], name: const u8[:]) -> VoiceAgentSpec {
    agent_spec_new(id, name)
}

// Typed events emitted by `VoiceSession`.
enum VoiceSessionEvent {
    PauseChanged { paused: bool },
    BargedIn { turn_number: i64 },
    SettingChanged { key: u8[..48] },
}

// --- Pure Domain Helpers (1:1 Rust L1674-1772) ---

fn speaker_amp_targets(st: VoiceCallStatus) -> f32, f32 {
    match st {
        Listening => { return 1.0, 0.18; },
        Thinking => { return 0.18, 0.45; },
        Speaking => { return 0.18, 1.0; },
        _ => { return 0.18, 0.18; },
    }
}

fn find_silence_gap(person: const f32[:], agent: const f32[:]) -> i64, i64, bool {
    let n = min(person.len, agent.len);
    if n < 12 { return 0, 0, false; }
    var has_p_end = false;
    var last_p_end: i64 = 0;
    var idx: i64 = 2;
    while idx < n - 4 {
        if person[idx - 1] > 0.12 && person[idx] <= 0.10 {
            has_p_end = true;
            last_p_end = idx;
        }
        if has_p_end && idx > last_p_end + 2 && agent[idx] > 0.12 {
            return last_p_end, idx, true;
        }
        idx += 1;
    }
    return 0, 0, false;
}

fn initial_waveform_buffers() -> f32[52], f32[52], i64, i64 {
    var pw: f32[52] = [0.02; 52];
    var aw: f32[52] = [0.02; 52];
    var pi: i64 = 3;
    while pi < 21 {
        let u: f32 = pi * 0.65;
        pw[pi] = clamp(0.28 + 0.56 * abs(sin(u)), 0.14, 0.90);
        pi += 1;
    }
    var ai: i64 = 29;
    while ai < WAVE_BINS {
        let u: f32 = ai * 0.72 + 0.4;
        aw[ai] = clamp(0.32 + 0.58 * abs(cos(u)), 0.15, 0.92);
        ai += 1;
    }
    return pw, aw, 21, 29;
}

fn compute_p50_ms(turns: const VoiceTurn[:]) -> i64 {
    var vals: i64[..32] = [];
    var idx: i64 = 0;
    while idx < turns.len && vals.len < MAX_TURNS {
        if turns[idx].has_latency {
            vals.push(total_ms(turns[idx].latency));
        }
        idx += 1;
    }
    if vals.len == 0 { return 0; }
    // Insertion sort ascending
    var si: i64 = 1;
    while si < vals.len {
        let key_v = vals[si];
        var sj = si - 1;
        while sj >= 0 && vals[sj] > key_v {
            vals[sj + 1] = vals[sj];
            sj -= 1;
        }
        vals[sj + 1] = key_v;
        si += 1;
    }
    let mid = vals.len / 2;
    if (vals.len % 2) == 1 {
        vals[mid]
    } else {
        (vals[mid - 1] + vals[mid]) / 2
    }
}

fn default_voice_turns() -> VoiceTurn[..32] {
    var out: VoiceTurn[..32] = [];
    out.resize(6, VoiceTurn {});
    out[0] = turn_new(
        "t1",
        VoiceSpeaker.Person,
        "Hi, I saw an unexpected charge on our workspace card this morning.",
    );
    out[1] = turn_new(
        "t2",
        VoiceSpeaker.Agent,
        "I see invoice #4821 on your account—let me check the billing cycle.",
    ).with_latency(latency_new(165, 68, 235, 120, 42));
    out[2] = turn_new(
        "t3",
        VoiceSpeaker.Person,
        "Right, we thought we were still on monthly seats.",
    );
    out[3] = turn_new(
        "t4",
        VoiceSpeaker.Agent,
        "Your plan switched to Annual Pro when two seats were added on October 12.",
    ).with_latency(latency_new(180, 72, 230, 112, 46));
    out[4] = turn_new(
        "t5",
        VoiceSpeaker.Person,
        "So why was I charged for the year instead of monthly?",
    );
    out[5] = turn_new(
        "t6",
        VoiceSpeaker.Agent,
        "Annual Pro bills upfront at a 20% discount—I can switch you back to monthly and refund the difference now.",
    )
    .with_spoken_words(11)
    .with_latency(latency_new(175, 70, 220, 115, 45));
    out
}

// --- Main Stateful Component (`VoiceSession`, backwards-compatible `type State = VoiceSession`) ---

struct VoiceSession {
    id: u8[..48] = [],
    agent: VoiceAgentSpec = VoiceAgentSpec {},
    has_subtitle: bool = true,
    subtitle: u8[..96] = [],
    person_name: u8[..64] = [],
    status: VoiceCallStatus = VoiceCallStatus.Speaking,
    turns: VoiceTurn[..32] = [],
    person_wave: f32[52] = [0.02; 52],
    agent_wave: f32[52] = [0.02; 52],
    pause_span_start: i64 = 21,
    pause_span_end: i64 = 29,
    budget_ms: i64 = 800,
    paused: bool = false,
    show_transcript: bool = true,
    noise_reduction: bool = true,
    record_call: bool = false,
    settings_open: bool = false,
    has_hovered_slice: bool = false,
    hovered_slice: i64 = 0,
    last_hover_slice: i64 = -1,
    pause_tip_open: bool = false,
    last_hover_pause: bool = false,
    base_call_secs: f32 = 99.0,
    call_accum_secs: f32 = 0.0,
    sample_accum: f32 = 0.0,
    cycle_clock: f32 = 2.2,
    prev_status: VoiceCallStatus = VoiceCallStatus.Speaking,
    person_amp_slide: kui_ui::Slide = kui_ui::Slide {},
    agent_amp_slide: kui_ui::Slide = kui_ui::Slide {},
    started_at_secs: f64 = 0.0,
    has_started_at: bool = false,
    last_frame_secs: f64 = 0.0,
    has_last_frame: bool = false,
    loading: bool = false,
    empty: bool = false,
    measured_width: f32 = DEFAULT_WIDTH,
    last_viewport_w: f32 = 0.0,
    last_wave_w: f32 = 362.0,
    last_bar_w: f32 = 438.0,
    has_toast: bool = false,
    toast_msg: u8[..128] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    event_log: VoiceSessionEvent[..32] = [],
}

type State = VoiceSession;

fn session_new(id: const u8[:] = "voice-session") -> VoiceSession {
    let pw, aw, g0, g1 = initial_waveform_buffers();
    let now = kui_ui::now_secs();
    VoiceSession {
        id: buf48(if id.len > 0 { id } else { "voice-session" }),
        agent: agent_spec_new("atlas", "Atlas"),
        has_subtitle: true,
        subtitle: buf96("Billing support"),
        person_name: buf64("Maya"),
        status: VoiceCallStatus.Speaking,
        turns: default_voice_turns(),
        person_wave: pw,
        agent_wave: aw,
        pause_span_start: g0,
        pause_span_end: g1,
        budget_ms: 800,
        paused: false,
        show_transcript: true,
        noise_reduction: true,
        record_call: false,
        settings_open: false,
        has_hovered_slice: false,
        hovered_slice: 0,
        last_hover_slice: -1,
        pause_tip_open: false,
        last_hover_pause: false,
        base_call_secs: 99.0,
        call_accum_secs: 0.0,
        sample_accum: 0.0,
        cycle_clock: 2.2,
        prev_status: VoiceCallStatus.Speaking,
        person_amp_slide: kui_ui::slide_new(0.18),
        agent_amp_slide: kui_ui::slide_new(1.0),
        started_at_secs: now,
        has_started_at: true,
        last_frame_secs: 0.0,
        has_last_frame: false,
        loading: false,
        empty: false,
        measured_width: DEFAULT_WIDTH,
        last_viewport_w: 0.0,
        last_wave_w: 362.0,
        last_bar_w: 438.0,
        has_toast: false,
        toast_timer: kui::ProToastTimer {},
        ..
    }
}

fn new(id: const u8[:] = "voice-session") -> VoiceSession {
    session_new(id)
}

// --- Fluent Builders (1:1 Rust L294-359) ---

fn with_agent(m: VoiceSession, id: const u8[:], name: const u8[:]) -> VoiceSession {
    var out = m;
    out.agent = agent_spec_new(id, name);
    out
}

fn with_subtitle(m: VoiceSession, subtitle: const u8[:]) -> VoiceSession {
    var out = m;
    if subtitle.len > 0 {
        out.has_subtitle = true;
        out.subtitle = buf96(subtitle);
    } else {
        out.has_subtitle = false;
        out.subtitle = buf96("");
    }
    out
}

fn with_subtitle(m: VoiceSession, has_subtitle: bool, subtitle: const u8[:]) -> VoiceSession {
    var out = m;
    out.has_subtitle = has_subtitle && subtitle.len > 0;
    out.subtitle = if out.has_subtitle { buf96(subtitle) } else { buf96("") };
    out
}

fn without_subtitle(m: VoiceSession) -> VoiceSession {
    var out = m;
    out.has_subtitle = false;
    out.subtitle = buf96("");
    out
}

fn with_person_name(m: VoiceSession, name: const u8[:]) -> VoiceSession {
    var out = m;
    out.person_name = buf64(name);
    out
}

fn with_status(m: VoiceSession, next_st: VoiceCallStatus) -> VoiceSession {
    var out = m;
    out.status = next_st;
    out.prev_status = next_st;
    let p_target, a_target = speaker_amp_targets(next_st);
    out.person_amp_slide = kui_ui::slide_new(p_target);
    out.agent_amp_slide = kui_ui::slide_new(a_target);
    out
}

fn with_turns(m: VoiceSession, turns: const VoiceTurn[:]) -> VoiceSession {
    var out = m;
    let count = min(turns.len, MAX_TURNS);
    out.turns.resize(count, VoiceTurn {});
    var idx: i64 = 0;
    while idx < count {
        out.turns[idx] = turns[idx];
        idx += 1;
    }
    out
}

fn with_budget_ms(m: VoiceSession, budget_ms: i64) -> VoiceSession {
    var out = m;
    out.budget_ms = min(max(200, budget_ms), 3000);
    out
}

fn with_paused(m: VoiceSession, paused: bool) -> VoiceSession {
    var out = m;
    out.paused = paused;
    if paused { out.has_last_frame = false; }
    out
}

fn with_show_transcript(m: VoiceSession, show: bool) -> VoiceSession {
    var out = m;
    out.show_transcript = show;
    out
}

fn with_loading(m: VoiceSession, loading: bool) -> VoiceSession {
    var out = m;
    out.loading = loading;
    out
}

fn with_empty(m: VoiceSession, empty: bool) -> VoiceSession {
    var out = m;
    out.empty = empty;
    out
}

// --- Getters, Events & Imperative Methods (1:1 Rust L361-421) ---

fn status(m: const VoiceSession&) -> VoiceCallStatus {
    m.status
}

fn is_paused(m: const VoiceSession&) -> bool {
    m.paused
}

fn p50_latency_ms(m: const VoiceSession&) -> i64 {
    compute_p50_ms(m.turns)
}

fn active_latency(m: const VoiceSession&) -> VoiceLatencyBreakdown {
    var idx = m.turns.len - 1;
    while idx >= 0 {
        if m.turns[idx].has_latency {
            return m.turns[idx].latency;
        }
        idx -= 1;
    }
    default_latency()
}

fn push_event(m: VoiceSession&, ev: VoiceSessionEvent) {
    if m.event_log.len >= MAX_EVENTS {
        var idx: i64 = 1;
        while idx < m.event_log.len {
            m.event_log[idx - 1] = m.event_log[idx];
            idx += 1;
        }
        m.event_log[MAX_EVENTS - 1] = ev;
    } else {
        let pos = m.event_log.len;
        m.event_log.resize(pos + 1, VoiceSessionEvent.PauseChanged { paused: false });
        m.event_log[pos] = ev;
    }
}

fn clear_events(m: VoiceSession&) {
    m.event_log.resize(0);
}

fn last_agent_turn_idx(m: const VoiceSession&) -> i64 {
    var idx = m.turns.len - 1;
    while idx >= 0 {
        if m.turns[idx].speaker == VoiceSpeaker.Agent {
            return idx;
        }
        idx -= 1;
    }
    -1
}

fn last_person_turn_idx(m: const VoiceSession&) -> i64 {
    var idx = m.turns.len - 1;
    while idx >= 0 {
        if m.turns[idx].speaker == VoiceSpeaker.Person {
            return idx;
        }
        idx -= 1;
    }
    -1
}

fn toggle_pause(m: VoiceSession&) {
    m.paused = !m.paused;
    m.has_last_frame = false;
    push_event(m, VoiceSessionEvent.PauseChanged { paused: m.paused });
}

fn barge_in_internal(m: VoiceSession&, zh: bool, rm: bool) {
    let ag_idx = last_agent_turn_idx(m);
    if ag_idx >= 0 {
        // Preserve exact words already spoken at interruption (never overwrite spoken_words!)
        m.turns[ag_idx].interrupted = true;
    }
    m.status = VoiceCallStatus.Listening;
    m.prev_status = VoiceCallStatus.Listening;
    m.person_amp_slide.duration(1.0, 0.24, rm);
    m.agent_amp_slide.duration(0.16, 0.24, rm);
    m.cycle_clock = 0.0;
    if m.paused {
        m.has_last_frame = false;
    }
    m.paused = false;
    let turn_number = m.turns.len;
    m.has_toast = true;
    m.toast_msg = buf128(tr_zh(
        zh,
        "Barged in — microphone active",
        "已打断智能体播报，麦克风已接管",
    ));
    m.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };
    push_event(m, VoiceSessionEvent.BargedIn { turn_number: turn_number });
}

fn barge_in(m: VoiceSession&) {
    let zh = kui::ui_language() == kui::UiLanguage.Chinese;
    let rm = kui::disabled_motion();
    barge_in_internal(m, zh, rm);
}

fn barge_in(m: VoiceSession&, ui: const kui_ui::Ui&) {
    let zh = is_zh(ui);
    let rm = kui::disabled_motion() || ui.reduced_motion;
    barge_in_internal(m, zh, rm);
}

// --- Speaker Envelope Slides & 90ms Ring-Buffer Simulation (1:1 Rust L423-496) ---

fn sync_speaker_slides(m: VoiceSession&, rm: bool) {
    if m.prev_status != m.status {
        m.prev_status = m.status;
        let p_target, a_target = speaker_amp_targets(m.status);
        m.person_amp_slide.duration(p_target, 0.28, rm);
        m.agent_amp_slide.duration(a_target, 0.28, rm);
    }
}

fn step_simulation_tick(m: VoiceSession&, p_gain: f32, a_gain: f32) {
    // 9.0s natural conversational loop:
    // 0.0..2.2s -> Listening (person wave active)
    // 2.2..3.1s -> Thinking (silence gap measured, both waves quiet)
    // 3.1..9.0s -> Speaking (agent wave active, words firm up one by one)
    var phase: f32 = m.cycle_clock % 9.0;
    if phase < 0.0 { phase += 9.0; }
    let next_st = if phase < 2.2 {
        VoiceCallStatus.Listening
    } else if phase < 3.1 {
        VoiceCallStatus.Thinking
    } else {
        VoiceCallStatus.Speaking
    };
    m.status = next_st;

    let t = m.call_accum_secs;
    let raw_p = clamp(0.35 + 0.55 * abs(sin(t * 6.3)) * abs(cos(t * 2.7 + 0.8)), 0.12, 0.94);
    let raw_a = clamp(0.30 + 0.62 * abs(sin(t * 7.1 + 0.4)) * abs(cos(t * 2.9)), 0.10, 0.96);

    var p_lvl: f32 = 0.02;
    var a_lvl: f32 = 0.02;
    match m.status {
        Listening => {
            p_lvl = clamp(raw_p * clamp(p_gain, 0.35, 1.0), 0.12, 0.94);
            a_lvl = clamp(0.02 + 0.08 * max(0.0, a_gain - 0.18), 0.02, 0.10);
        },
        Thinking => {
            p_lvl = 0.02;
            a_lvl = 0.02;
        },
        Speaking => {
            p_lvl = clamp(0.02 + 0.08 * max(0.0, p_gain - 0.18), 0.02, 0.10);
            a_lvl = clamp(raw_a * clamp(a_gain, 0.35, 1.0), 0.10, 0.96);
        },
        _ => {
            p_lvl = 0.02;
            a_lvl = 0.02;
        },
    }

    // Shift 52-bin ring buffers left by 1 and push newest sample
    var bi: i64 = 0;
    while bi < WAVE_BINS - 1 {
        m.person_wave[bi] = m.person_wave[bi + 1];
        m.agent_wave[bi] = m.agent_wave[bi + 1];
        bi += 1;
    }
    m.person_wave[WAVE_BINS - 1] = p_lvl;
    m.agent_wave[WAVE_BINS - 1] = a_lvl;

    // Update spoken word frontier on the last agent turn
    let ag_idx = last_agent_turn_idx(m);
    if ag_idx >= 0 {
        let total_w = max(1, count_words(m.turns[ag_idx].text));
        if m.status == VoiceCallStatus.Speaking {
            m.turns[ag_idx].interrupted = false;
            let frac = clamp((phase - 3.1) / 5.2, 0.08, 1.0);
            let revealed_raw = ceil((total_w as f64) * frac) as i64;
            let revealed = min(max(1, revealed_raw), total_w);
            m.turns[ag_idx].has_spoken_words = true;
            m.turns[ag_idx].spoken_words = revealed;
        } else if m.status == VoiceCallStatus.Thinking {
            m.turns[ag_idx].has_spoken_words = true;
            m.turns[ag_idx].spoken_words = 0;
        }
    }

    // Locate most recent person->agent silence gap in the wave buffers
    let g0, g1, found = find_silence_gap(m.person_wave, m.agent_wave);
    if found {
        m.pause_span_start = g0;
        m.pause_span_end = g1;
    }
}

// --- Interaction, Hover, Outside-Click & Keyboard Handling ---

fn handle_interactions(m: VoiceSession&, ui: kui_ui::Ui&, base: u64, zh: bool, rm: bool) {
    // 1. Scan keyboard (`Escape`) and outside-click (`MouseDown`) events
    var has_escape = false;
    var clicked_outside_settings = false;

    let s_btn_b = ui.bounds_of(settings_btn_eid(base));
    let s_panel_b = ui.bounds_of(settings_panel_eid(base));

    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kn = ui.event_key_name(ev);
            if key_is_escape(kn) {
                has_escape = true;
            }
        } else if ev.kind == kui_ui::UiEventKind.MouseDown && m.settings_open {
            let pt = kui_ui::point(ev.x, ev.y);
            let in_btn = s_btn_b.size.width > 0.0 && s_btn_b.contains(pt);
            let in_panel = s_panel_b.size.width > 0.0 && s_panel_b.contains(pt);
            if s_panel_b.size.width > 0.0 && !in_btn && !in_panel {
                clicked_outside_settings = true;
            }
        }
        ev_i += 1;
    }

    // 2. Outside-click dismissal for floating settings menu
    if clicked_outside_settings {
        m.settings_open = false;
    }

    // 3. Two-step `Escape`: closes `settings_open` first, then `pause_tip_open` (1:1 Rust L498-508)
    if has_escape {
        if m.settings_open {
            m.settings_open = false;
        } else if m.pause_tip_open {
            m.pause_tip_open = false;
        }
    }

    // 4. Settings trigger & floating menu option toggles
    if ui.was_clicked(settings_btn_eid(base)) {
        m.settings_open = !m.settings_open;
    }
    if ui.was_clicked(opt_transcript_eid(base)) {
        m.show_transcript = !m.show_transcript;
        push_event(m, VoiceSessionEvent.SettingChanged { key: buf48("show_transcript") });
    }
    if ui.was_clicked(opt_noise_eid(base)) {
        m.noise_reduction = !m.noise_reduction;
        push_event(m, VoiceSessionEvent.SettingChanged { key: buf48("noise_reduction") });
    }
    if ui.was_clicked(opt_record_eid(base)) {
        m.record_call = !m.record_call;
        push_event(m, VoiceSessionEvent.SettingChanged { key: buf48("record_call") });
    }
    if ui.was_clicked(opt_b600_eid(base)) {
        m.budget_ms = 600;
        push_event(m, VoiceSessionEvent.SettingChanged { key: buf48("budget_600") });
    }
    if ui.was_clicked(opt_b800_eid(base)) {
        m.budget_ms = 800;
        push_event(m, VoiceSessionEvent.SettingChanged { key: buf48("budget_800") });
    }

    // 5. Silence pause badge hover preview (edge-triggered like GPUI on_hover) + click toggle
    let p_pill_id = pause_pill_eid(base);
    let cur_hover_pause = ui.is_hovered(p_pill_id);
    if ui.was_clicked(p_pill_id) {
        m.last_hover_pause = cur_hover_pause;
        m.pause_tip_open = !m.pause_tip_open;
    } else if cur_hover_pause != m.last_hover_pause {
        m.last_hover_pause = cur_hover_pause;
        m.pause_tip_open = cur_hover_pause;
    }

    // 6. Legend slice hover preview (edge-triggered) + click toggle
    var cur_hover_slice: i64 = -1;
    var clicked_slice: i64 = -1;
    var li: i64 = 0;
    while li < 5 {
        let lid = leg_eid(base, li);
        if ui.is_hovered(lid) { cur_hover_slice = li; }
        if ui.was_clicked(lid) { clicked_slice = li; }
        li += 1;
    }
    if clicked_slice >= 0 {
        m.last_hover_slice = cur_hover_slice;
        if m.has_hovered_slice && m.hovered_slice == clicked_slice {
            m.has_hovered_slice = false;
            m.hovered_slice = 0;
        } else {
            m.has_hovered_slice = true;
            m.hovered_slice = clicked_slice;
        }
    } else if cur_hover_slice != m.last_hover_slice {
        m.last_hover_slice = cur_hover_slice;
        if cur_hover_slice >= 0 {
            m.has_hovered_slice = true;
            m.hovered_slice = cur_hover_slice;
        } else {
            m.has_hovered_slice = false;
            m.hovered_slice = 0;
        }
    }

    // 7. Footer Pause / Resume & Barge in buttons
    if ui.was_clicked(pause_btn_eid(base)) {
        toggle_pause(m);
    }
    if ui.was_clicked(barge_btn_eid(base)) {
        barge_in_internal(m, zh, rm);
    }
}

// --- Tactile Controls (1:1 `pro_tactile`, `pro_icon_btn`, `pro_btn` in `pro_chrome.rs`) ---

struct TactileRowSpec {
    eid: u64 = 0,
    aria: const u8[:] = "",
    radius: f32 = 6.0,
    rest_bg: kgpui::Hsla = kgpui::Hsla { .. },
    hover_bg: kgpui::Hsla = kgpui::Hsla { .. },
    border: kgpui::Hsla = kgpui::Hsla { .. },
    elevated_hover: bool = false,
    full_width: bool = false,
    has_checked: bool = false,
    checked_val: bool = false,
}

fn render_tactile(
    ui: kui_ui::Ui&,
    spec: TactileRowSpec,
    inner: kui_ui::El,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(spec.eid, "vsn-tac-hov"), ui.is_hovered(spec.eid));
    let down = kui::pro_snappy(ui, eid_key(spec.eid, "vsn-tac-prs"), ui.control_pressed(spec.eid));
    let face_bg = kui::pro_mix_color(spec.rest_bg, spec.hover_bg, hov);
    let b = ui.bounds_of(spec.eid);
    let bw = if b.size.width > 1.0 { b.size.width } else { 72.0 };
    let bh = if b.size.height > 1.0 { b.size.height } else { 28.0 };
    let ix = clamp(bw * 0.022 * down, 0.0, 2.0);
    let iy = clamp(bh * 0.042 * down, 0.0, 1.3);

    var face = kui_ui::div(ui)
        .absolute()
        .left(ix)
        .right(ix)
        .top(iy)
        .bottom(iy)
        .rounded(spec.radius);
    if face_bg.a > 0.001 {
        face = face.bg(face_bg);
    }
    if spec.border.a > 0.001 {
        face = face.border_1().border_color(spec.border);
    }
    if !p.dark && spec.elevated_hover && hov > 0.02 && down < 0.7 {
        let sh_a = 0.045 * hov * (1.0 - down);
        face = face.shadow(kui_ui::box_shadow(kgpui::black().opacity(sh_a), kui_ui::point(0.0, 1.0), 2.0, 0.0));
    }

    var btn = kui_ui::div(ui)
        .id_u64(spec.eid)
        .role(kgpui::Role.Button)
        .aria_label(spec.aria)
        .tab_index(0)
        .relative()
        .rounded(spec.radius)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(face)
        .child(inner.relative());

    if spec.full_width {
        btn = btn.w_full();
    } else {
        btn = btn.flex_none();
    }
    if spec.has_checked {
        btn = btn.checked(spec.checked_val);
    }
    btn
}

fn render_settings_icon_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    active: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "ibtn-hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "ibtn-prs"), ui.control_pressed(eid));
    let act = kui::pro_phase(ui, eid_key(eid, "ibtn-act"), active, 0.18, 0.18);
    let base_bg = kui::pro_mix_color(kgpui::transparent_black(), p.chip, act);
    let face_bg = kui::pro_mix_color(base_bg, p.hover, hov * (1.0 - 0.35 * act));
    let fg = kui::pro_mix_color(kui::pro_mix_color(p.muted, p.ink, act), p.ink, hov * 0.75);
    let icon_px: f32 = (clamp(round(28.0 * 0.56), 12.0, 16.0) as f32) * (1.0 - 0.10 * down);
    let inset_px = 1.3 * down;

    var face = kui_ui::div(ui)
        .absolute()
        .left(inset_px)
        .right(inset_px)
        .top(inset_px)
        .bottom(inset_px)
        .rounded(7.0);
    if face_bg.a > 0.001 {
        face = face.bg(face_bg);
    }

    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .expanded(active)
        .tab_index(0)
        .size(28.0)
        .relative()
        .flex_none()
        .rounded(7.0)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(face)
        .child(kui_ui::div(ui).relative().child(kui::pro_icon(ui, kui::ProIcon.Sliders, icon_px, fg)))
}

fn render_action_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    swap_id: u64,
    label: const u8[:],
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
    p: kui::ProPalette,
) -> kui_ui::El {
    let down = kui::pro_snappy(ui, eid_key(eid, "vsn-tac-prs"), ui.control_pressed(eid));
    let rest_bg = match style_kind {
        Primary => p.primary,
        _ => p.card,
    };
    let hover_bg = match style_kind {
        Primary => kui::pro_mix_color(p.primary, p.on_primary, 0.12),
        _ => p.chip_hover,
    };
    let fg = match style_kind {
        Primary => p.on_primary,
        _ => p.ink,
    };
    let bdr = match style_kind {
        Primary => kgpui::transparent_black(),
        _ => p.line_strong,
    };

    let lbl_el = if swap_id != 0 {
        kui::pro_swap_label(ui, swap_id, label, 12.5, fg, true)
    } else {
        kui_ui::text_el(ui, label)
            .text_size(12.5)
            .font_medium()
            .text_color(fg)
            .whitespace_nowrap()
    };

    let inner = kui_ui::div(ui)
        .h(28.0)
        .px_pad(9.0)
        .top(0.5 * down)
        .flex_row()
        .items_center()
        .justify_center()
        .gap(5.0)
        .child(kui::pro_icon(ui, icon, 13.0 * (1.0 - 0.05 * down), fg))
        .child(lbl_el);

    render_tactile(
        ui,
        TactileRowSpec {
            eid: eid,
            aria: label,
            radius: 7.0,
            rest_bg: rest_bg,
            hover_bg: hover_bg,
            border: bdr,
            elevated_hover: true,
            full_width: false,
            has_checked: false,
            checked_val: false,
        },
        inner,
        p,
    )
}

// --- Visual Sub-Builders (1:1 Rust `voice_session.rs`) ---

fn render_person_dot(ui: kui_ui::Ui&, person_name: const u8[:], p: kui::ProPalette) -> kui_ui::El {
    let init = kui::person_initials(person_name);
    var ch_buf: u8[..4] = [];
    if init.len == 0 {
        ch_buf.push('Y');
    } else {
        let _, first_end = kui_ui::utf8_next(init, 0);
        ch_buf.append(init[0..first_end]);
    }
    kui_ui::div(ui)
        .size(16.0)
        .flex_none()
        .rounded_full()
        .bg(p.chip)
        .border_1()
        .border_color(p.line_strong)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, ch_buf)
                .text_size(9.0)
                .font_semibold()
                .text_color(p.text)
                .whitespace_nowrap()
        )
}

fn render_rolling_text(
    ui: kui_ui::Ui&,
    id: u64,
    val: i64,
    prefix: const u8[:],
    suffix: const u8[:],
    size_px: f32,
    medium: bool,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, id, val);
    let rounded_n = floor(max(0.0, shown) + 0.5) as i64;
    let txt = fmt_prefix_num_suffix(prefix, rounded_n, suffix);
    var el = kui_ui::text_el(ui, txt)
        .relative()
        .top(dy)
        .text_size(size_px)
        .text_color(color)
        .whitespace_nowrap();
    if medium { el = el.font_medium(); }
    el
}

fn render_settings_toggle_row(
    ui: kui_ui::Ui&,
    row_eid: u64,
    chk_eid: u64,
    label: const u8[:],
    checked: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let inner = kui_ui::div(ui)
        .w_full()
        .h(30.0)
        .px_pad(8.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::text_el(ui, label)
                .text_size(12.5)
                .text_color(p.ink)
                .whitespace_nowrap()
        )
        .child(kui::pro_check_draw(ui, chk_eid, checked, 13.0, false, p.ink));

    render_tactile(
        ui,
        TactileRowSpec {
            eid: row_eid,
            aria: label,
            radius: 6.0,
            rest_bg: kgpui::transparent_black(),
            hover_bg: p.hover,
            border: kgpui::transparent_black(),
            elevated_hover: false,
            full_width: true,
            has_checked: true,
            checked_val: checked,
        },
        inner,
        p,
    )
}

fn render_floating_settings_menu(
    m: const VoiceSession&,
    ui: kui_ui::Ui&,
    base: u64,
    zh: bool,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El, bool {
    let amt = kui::pro_phase(ui, settings_pres_eid(base), m.settings_open, 0.20, 0.15);
    if !m.settings_open && amt <= 0.003 {
        return kui_ui::div(ui).absolute(), false;
    }
    let dy: f32 = if rm { 0.0 } else { 5.0 * (1.0 - amt) };

    let tr_row = render_settings_toggle_row(
        ui,
        opt_transcript_eid(base),
        chk_transcript_eid(base),
        tr_zh(zh, "Show transcript", "显示实时字幕"),
        m.show_transcript,
        p,
    );
    let nr_row = render_settings_toggle_row(
        ui,
        opt_noise_eid(base),
        chk_noise_eid(base),
        tr_zh(zh, "Noise reduction", "AI 降噪"),
        m.noise_reduction,
        p,
    );
    let rec_row = render_settings_toggle_row(
        ui,
        opt_record_eid(base),
        chk_record_eid(base),
        tr_zh(zh, "Record call", "通话录音"),
        m.record_call,
        p,
    );
    let bud_600 = render_settings_toggle_row(
        ui,
        opt_b600_eid(base),
        chk_b600_eid(base),
        "600 ms budget",
        m.budget_ms == 600,
        p,
    );
    let bud_800 = render_settings_toggle_row(
        ui,
        opt_b800_eid(base),
        chk_b800_eid(base),
        "800 ms budget",
        m.budget_ms == 800,
        p,
    );

    let panel = kui_ui::div(ui)
        .id_u64(settings_panel_eid(base))
        .role(kgpui::Role.Menu)
        .aria_label(tr_zh(zh, "Call settings", "通话设置"))
        .w(SETTINGS_MENU_W)
        .p(4.0)
        .rounded(10.0)
        .bg(if p.dark { kui_ui::rgb(0x202024) } else { p.card })
        .border_1()
        .border_color(p.line_strong)
        .shadow_lg()
        .flex_col()
        .gap(2.0)
        .child(tr_row)
        .child(nr_row)
        .child(rec_row)
        .child(
            kui_ui::div(ui)
                .mt(3.0)
                .pt(4.0)
                .border_t_1()
                .border_color(p.line)
                .flex_col()
                .child(
                    kui_ui::div(ui)
                        .px_pad(8.0)
                        .py_pad(3.0)
                        .child(
                            kui_ui::text_el(ui, tr_zh(zh, "Latency target", "延迟预算线"))
                                .text_size(11.0)
                                .text_color(p.muted)
                                .whitespace_nowrap()
                        )
                )
                .child(bud_600)
                .child(bud_800)
        );

    let floating = kui_ui::div(ui)
        .overlay()
        .absolute()
        .top(32.0)
        .right(0.0)
        .child(
            kui_ui::div(ui)
                .relative()
                .top(dy)
                .opacity(amt)
                .child(panel)
        );
    return floating, true;
}

fn render_words_row(
    ui: kui_ui::Ui&,
    has_turn: bool,
    turn: const VoiceTurn&,
    is_agent: bool,
    cur_status: VoiceCallStatus,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var words_wrap = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap_x(3.5)
        .gap_y(2.0);

    if !has_turn { return words_wrap; }

    let total_w = count_words(turn.text);
    let spoken = if turn.has_spoken_words { turn.spoken_words } else { total_w };

    if is_agent && cur_status == VoiceCallStatus.Thinking && spoken == 0 {
        return words_wrap.child(
            kui_ui::text_el(ui, tr_zh(zh, "Preparing reply…", "正在组织语音回复…"))
                .text_size(13.0)
                .line_height(19.0)
                .text_color(p.muted)
        );
    }

    var wi: i64 = 0;
    var pos: i64 = 0;
    let txt_len = turn.text.len;
    while pos < txt_len {
        while pos < txt_len && is_ascii_ws(turn.text[pos]) {
            pos += 1;
        }
        if pos >= txt_len { break; }
        let start = pos;
        while pos < txt_len && !is_ascii_ws(turn.text[pos]) {
            pos += 1;
        }
        let said = wi < spoken;
        words_wrap = words_wrap.child(
            kui_ui::text_el(ui, turn.text[start..pos])
                .text_size(13.0)
                .line_height(19.0)
                .text_color(if said { p.ink } else { p.faint })
                .whitespace_nowrap()
                .flex_none()
        );
        wi += 1;
    }

    if turn.interrupted {
        words_wrap = words_wrap.child(
            kui_ui::div(ui)
                .h(18.0)
                .px_pad(6.0)
                .rounded(5.0)
                .bg(p.chip)
                .flex_none()
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Interrupted", "已打断"))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(p.text)
                        .whitespace_nowrap()
                )
        );
    }

    words_wrap
}

fn render_waveform_lanes_canvas(
    m: const VoiceSession&,
    ui: kui_ui::Ui&,
    bw: f32,
    bh: f32,
    person_gain: f32,
    agent_gain: f32,
    glide_frac: f32,
    shimmer_u: f32,
    is_thinking: bool,
    over_budget: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    if bw < 20.0 || bh < 30.0 {
        return kui_ui::canvas_el(ui, max(1.0, bw), max(1.0, bh), dl.vertices);
    }

    let n = WAVE_BINS;
    let step_x = bw / n;
    let y_person: f32 = 18.0;
    let y_mid: f32 = bh * 0.5;
    let y_agent: f32 = bh - 18.0;
    let max_half: f32 = 13.5;

    let person_col = p.ink.opacity(clamp(0.60 + 0.34 * person_gain, 0.60, 0.94));
    let agent_col = p.blue.opacity(clamp(0.68 + 0.32 * agent_gain, 0.68, 1.0));
    let dot_col = p.line_strong;
    let bracket_col = if over_budget {
        p.red_ink.opacity(0.68)
    } else {
        p.muted.opacity(0.62)
    };

    var idx: i64 = 0;
    while idx < n {
        let x = (idx + 0.5 - glide_frac) * step_x;
        if x >= 1.0 && x <= bw - 1.0 {
            // Left-edge soft fade (first 16% of track)
            let edge_fade = clamp(x / (bw * 0.16), 0.18, 1.0);

            // Top lane: Person
            let pv = kui_ui::clamp01(m.person_wave[idx]);
            let ph = if pv < 0.06 { 1.0 } else { max(2.2, pv * max_half) };
            pb.reset();
            pb.move_to(kui_ui::point(x, y_person - ph));
            pb.line_to(kui_ui::point(x, y_person + ph));
            let pc = if pv < 0.06 { dot_col.opacity(edge_fade) } else { person_col.opacity(edge_fade) };
            pb.stroke_into(dl, 2.0, pc, false);

            // Bottom lane: Agent (with blue shimmer wave while Thinking)
            let av = kui_ui::clamp01(m.agent_wave[idx]);
            let ah = if av < 0.06 { 1.0 } else { max(2.2, av * max_half) };
            pb.reset();
            pb.move_to(kui_ui::point(x, y_agent - ah));
            pb.line_to(kui_ui::point(x, y_agent + ah));
            let u: f32 = (idx as f32) / n;
            let ac = if av >= 0.06 {
                agent_col.opacity(edge_fade)
            } else if is_thinking && abs(u - shimmer_u) < 0.16 {
                let glint = 1.0 - (abs(u - shimmer_u) / 0.16);
                agent_col.opacity(0.25 + 0.65 * glint)
            } else {
                dot_col.opacity(edge_fade)
            };
            pb.stroke_into(dl, 2.0, ac, false);
        }
        idx += 1;
    }

    // Silence pause bracket between person speech end and agent speech start
    let max_r0 = max(6.0, bw - 30.0);
    let max_r1 = max(6.0, bw - 4.0);
    let gx0 = clamp(m.pause_span_start * step_x, 6.0, max_r0);
    let min_r1 = min(gx0 + 24.0, max_r1);
    let gx1 = clamp(m.pause_span_end * step_x, min_r1, max_r1);

    pb.reset();
    pb.move_to(kui_ui::point(gx0, y_mid - 4.5));
    pb.line_to(kui_ui::point(gx0, y_mid + 4.5));
    pb.stroke_into(dl, 1.15, bracket_col, false);

    pb.reset();
    pb.move_to(kui_ui::point(gx0, y_mid));
    pb.line_to(kui_ui::point(gx1, y_mid));
    pb.stroke_into(dl, 1.15, bracket_col, false);

    pb.reset();
    pb.move_to(kui_ui::point(gx1, y_mid - 4.5));
    pb.line_to(kui_ui::point(gx1, y_mid + 4.5));
    pb.stroke_into(dl, 1.15, bracket_col, false);

    kui_ui::canvas_el(ui, bw, bh, dl.vertices)
}

fn render_floating_pause_tooltip(
    m: const VoiceSession&,
    ui: kui_ui::Ui&,
    base: u64,
    total_ms_v: i64,
    lat: VoiceLatencyBreakdown,
    mid_ratio: f32,
    wave_w: f32,
    zh: bool,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El, bool {
    let tip_amt = kui::pro_phase(ui, pause_tip_pres_eid(base), m.pause_tip_open, 0.20, 0.15);
    if !m.pause_tip_open && tip_amt <= 0.003 {
        return kui_ui::div(ui).absolute(), false;
    }
    let dy: f32 = if rm { 0.0 } else { 5.0 * (1.0 - tip_amt) };
    let tip_bg = if p.dark { kui_ui::rgb(0xf4f4f5) } else { kui_ui::rgb(0x18181b) };
    let tip_fg = if p.dark { kui_ui::rgb(0x111113) } else { kui_ui::rgb(0xfafafa) };
    let tip_left = clamp(mid_ratio * wave_w - 92.0, 0.0, max(0.0, wave_w - PAUSE_TIP_W));
    let total_lbl = fmt_prefix_num_suffix("", total_ms_v, " ms");
    let breakdown_lbl = fmt_tip_breakdown(lat);

    let box_el = kui_ui::div(ui)
        .id_u64(pause_tip_panel_eid(base))
        .w(PAUSE_TIP_W)
        .p(8.0)
        .rounded(8.0)
        .bg(tip_bg)
        .shadow_md()
        .flex_col()
        .gap(4.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .child(
                    kui_ui::text_el(ui, total_lbl)
                        .text_size(11.0)
                        .font_semibold()
                        .text_color(tip_fg)
                        .whitespace_nowrap()
                )
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "silence gap", "轮次静音间隔"))
                        .text_size(11.0)
                        .text_color(tip_fg.opacity(0.7))
                        .whitespace_nowrap()
                )
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .pt(4.0)
                .border_t_1()
                .border_color(kgpui::hsla(0.0, 0.0, 0.5, 0.25))
                .flex_row()
                .items_center()
                .justify_between()
                .child(
                    kui_ui::text_el(ui, "STT + LLM + TTS")
                        .text_size(11.0)
                        .text_color(tip_fg)
                        .whitespace_nowrap()
                )
                .child(
                    kui_ui::text_el(ui, breakdown_lbl)
                        .text_size(11.0)
                        .text_color(tip_fg)
                        .whitespace_nowrap()
                )
        );

    let floating = kui_ui::div(ui)
        .overlay()
        .absolute()
        .bottom(54.0)
        .left(tip_left)
        .child(
            kui_ui::div(ui)
                .relative()
                .top(dy)
                .opacity(tip_amt)
                .child(box_el)
        );
    return floating, true;
}

fn render_stat_pill_icon(
    ui: kui_ui::Ui&,
    compact: bool,
    icon: kui::ProIcon,
    use_gauge_svg: bool,
    body_el: kui_ui::El,
    p: kui::ProPalette,
) -> kui_ui::El {
    var pill = kui_ui::div(ui)
        .h(22.0)
        .px_pad(7.0)
        .rounded(6.0)
        .bg(p.chip)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(5.0);
    if !compact {
        if use_gauge_svg {
            pill = pill.child(kui::pro_svg(ui, GAUGE_STAT_SVG, 13.0, 24.0, p.muted));
        } else {
            pill = pill.child(kui::pro_icon(ui, icon, 13.0, p.muted));
        }
    }
    pill.child(body_el)
}

// --- Primary Render Entry Point (1:1 Rust `impl Render for VoiceSession`) ---

fn render(m: VoiceSession&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = is_zh(ui);
    let base = root_eid(m.id);
    let now = kui_ui::now_secs();
    let root_aria = fmt_root_aria(m.agent.name);

    if !m.has_started_at || now < m.started_at_secs {
        m.started_at_secs = now;
        m.has_started_at = true;
    }

    // 1. Responsive width sensing (`measured_width` & `compact < 400.0`, 1:1 Rust L534-535 & L1653-1668)
    let same_vp = m.last_viewport_w > 0.5 && abs(m.last_viewport_w - ui.viewport_w) < 0.5;
    m.last_viewport_w = ui.viewport_w;
    let meas_root_w = ui.bounds_of(base).size.width;
    let width: f32 = if same_vp && meas_root_w > 10.0 {
        min(meas_root_w, if ui.viewport_w > 10.0 { ui.viewport_w } else { meas_root_w })
    } else if ui.viewport_w > 10.0 {
        ui.viewport_w
    } else {
        m.measured_width
    };
    if abs(width - m.measured_width) > 1.0 {
        m.measured_width = width;
        ui.request_animation_frame();
    }
    let compact = m.measured_width < COMPACT_BP;

    // 2. Loading skeleton state (1:1 Rust L538-564)
    if m.loading {
        if !rm {
            ui.request_animation_frame();
        }
        let skel_max_w = max(80.0, min(CARD_MAX_W, m.measured_width) - 42.0);
        return kui_ui::div(ui)
            .id_u64(base)
            .role(kgpui::Role.Region)
            .aria_label(root_aria)
            .w_full()
            .min_w_0()
            .flex_row()
            .justify_center()
            .child(
                kui_ui::div(ui)
                    .id_u64(card_eid(base))
                    .w_full()
                    .max_w(CARD_MAX_W)
                    .rounded(10.0)
                    .bg(p.card)
                    .border_1()
                    .border_color(p.line)
                    .shadow(vsn_card_shadow(p.dark))
                    .p(20.0)
                    .flex_col()
                    .gap(14.0)
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(180.0, skel_max_w), 16.0, 5.0, 0.1))
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(420.0, skel_max_w), 92.0, 8.0, 0.35))
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(420.0, skel_max_w), 80.0, 8.0, 0.6))
            );
    }

    // 3. Empty state (1:1 Rust L566-586)
    if m.empty {
        return kui_ui::div(ui)
            .id_u64(base)
            .role(kgpui::Role.Region)
            .aria_label(root_aria)
            .w_full()
            .min_w_0()
            .flex_row()
            .justify_center()
            .child(
                kui_ui::div(ui)
                    .id_u64(card_eid(base))
                    .w_full()
                    .max_w(CARD_MAX_W)
                    .rounded(10.0)
                    .bg(p.card)
                    .border_1()
                    .border_color(p.line)
                    .shadow(vsn_card_shadow(p.dark))
                    .py_pad(48.0)
                    .px_pad(24.0)
                    .flex_col()
                    .items_center()
                    .justify_center()
                    .gap(10.0)
                    .child(
                        kui_ui::div(ui)
                            .size(40.0)
                            .rounded(10.0)
                            .bg(p.chip)
                            .border_1()
                            .border_color(p.line)
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .child(kui::pro_icon(ui, kui::ProIcon.Mic, 18.0, p.muted))
                    )
                    .child(
                        kui_ui::text_el(ui, tr_zh(zh, "No active voice call", "当前无活跃语音通话"))
                            .text_size(14.0)
                            .font_medium()
                            .text_color(p.ink)
                    )
                    .child(
                        kui_ui::div(ui)
                            .max_w(320.0)
                            .child(
                                kui_ui::text_el(
                                    ui,
                                    tr_zh(
                                        zh,
                                        "Connect a live voice session to inspect bidirectional waveforms and turn latency.",
                                        "建立实时语音会话后即可查看双向声波轨道与端到端延迟拆解。",
                                    ),
                                )
                                .text_size(13.0)
                                .line_height(19.0)
                                .text_color(p.muted)
                                .text_center()
                            )
                    )
            );
    }

    // 4. Process clicks, hover edges, outside-click dismissal, and `Escape` keyboard shortcuts
    handle_interactions(m, ui, base, zh, rm);

    // 5. Sample smooth Slide speaker amplitude envelopes across turn handoffs (1:1 Rust L588-591)
    sync_speaker_slides(m, rm);
    let p_amp_raw, p_amp_mov = m.person_amp_slide.value(rm);
    let a_amp_raw, a_amp_mov = m.agent_amp_slide.value(rm);
    if p_amp_mov || a_amp_mov {
        ui.request_animation_frame();
    }
    let person_gain = kui_ui::clamp01(p_amp_raw);
    let agent_gain = kui_ui::clamp01(a_amp_raw);

    // 6. Advance live 90ms audio waveform bins & call timer unless paused or ended (STILL ticks under `rm`!)
    if !m.paused && m.status != VoiceCallStatus.Ended {
        if m.has_last_frame {
            var dt: f32 = (now - m.last_frame_secs) as f32;
            if dt < 0.0 { dt = 0.0; }
            if dt > MAX_FRAME_DT_SECS { dt = MAX_FRAME_DT_SECS; }
            m.call_accum_secs += dt;
            m.cycle_clock += dt;
            m.sample_accum += dt;
            while m.sample_accum >= SAMPLE_TICK_SECS {
                m.sample_accum -= SAMPLE_TICK_SECS;
                step_simulation_tick(m, person_gain, agent_gain);
                sync_speaker_slides(m, rm);
            }
        }
        m.last_frame_secs = now;
        m.has_last_frame = true;
        ui.request_animation_frame();
    } else {
        m.has_last_frame = false;
    }

    // Re-sample envelopes after any phase transition inside simulation ticks so `rm` reflects immediately
    let p_amp_post, p_post_mov = m.person_amp_slide.value(rm);
    let a_amp_post, a_post_mov = m.agent_amp_slide.value(rm);
    if p_post_mov || a_post_mov {
        ui.request_animation_frame();
    }
    let person_gain_eff = kui_ui::clamp01(p_amp_post);
    let agent_gain_eff = kui_ui::clamp01(a_amp_post);

    // Measure exact responsive widths for waveform canvas & stacked bar
    let card_w_est = min(CARD_MAX_W, max(200.0, m.measured_width));
    let label_col_w: f32 = if compact { 22.0 } else { 68.0 };
    let wave_w_est = max(80.0, card_w_est - 42.0 - label_col_w - 8.0);
    let meas_wave_w = ui.bounds_of(wave_track_eid(base)).size.width;
    let wave_w: f32 = if same_vp && meas_wave_w > 20.0 { meas_wave_w } else { wave_w_est };
    if abs(wave_w - m.last_wave_w) > 1.0 {
        m.last_wave_w = wave_w;
        ui.request_animation_frame();
    }

    let bar_w_est = max(80.0, card_w_est - 42.0);
    let meas_bar_w = ui.bounds_of(stacked_bar_eid(base)).size.width;
    let bar_w: f32 = if same_vp && meas_bar_w > 20.0 { meas_bar_w } else { bar_w_est };
    if abs(bar_w - m.last_bar_w) > 1.0 {
        m.last_bar_w = bar_w;
        ui.request_animation_frame();
    }

    let agent_busy = (m.status == VoiceCallStatus.Thinking || m.status == VoiceCallStatus.Speaking) && !m.paused;
    let agent_seed: const u8[:] = if ascii_eq_ci(m.agent.id, "atlas") || ascii_eq_ci(m.agent.name, "atlas") {
        "claude"
    } else {
        m.agent.id
    };

    // 7. Header + Floating Call Settings Menu (`.overlay()`, ZERO height push)
    let settings_menu_el, has_settings_menu = render_floating_settings_menu(m, ui, base, zh, rm, p);

    var head_left = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(kui::agent_avatar(ui, agent_seed, 22.0, p.blue, agent_busy))
        .child(
            kui_ui::text_el(ui, m.agent.name)
                .text_size(13.0)
                .font_medium()
                .text_color(p.strong)
                .whitespace_nowrap()
        );

    if m.has_subtitle && m.subtitle.len > 0 && !compact {
        head_left = head_left
            .child(kui_ui::text_el(ui, "·").text_size(13.0).text_color(p.faint).whitespace_nowrap())
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .child(
                        kui_ui::text_el(ui, m.subtitle)
                            .text_size(13.0)
                            .text_color(p.muted)
                            .truncate()
                    )
            );
    }

    var settings_wrap = kui_ui::div(ui)
        .relative()
        .flex_none()
        .child(render_settings_icon_btn(
            ui,
            settings_btn_eid(base),
            tr_zh(zh, "Call settings", "通话设置"),
            m.settings_open,
            p,
        ));
    if has_settings_menu {
        settings_wrap = settings_wrap.child(settings_menu_el);
    }

    let head = kui_ui::div(ui)
        .w_full()
        .px_pad(20.0)
        .pt(16.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(head_left)
        .child(settings_wrap);

    // 8. Turn badge + Status swap + Folding Live Transcript
    let turn_num = max(1, m.turns.len);
    let turn_title = fmt_prefix_num_suffix(tr_zh(zh, "Turn ", "第 "), turn_num, "");

    var status_lbl: const u8[:] = "";
    var status_bg: kgpui::Hsla = p.chip;
    var status_fg: kgpui::Hsla = p.muted;
    match m.status {
        Listening => {
            status_lbl = tr_zh(zh, "Listening", "正在倾听");
            status_bg = p.green_soft;
            status_fg = p.green_ink;
        },
        Thinking => {
            status_lbl = tr_zh(zh, "Thinking", "思考响应中");
            status_bg = p.accent_soft;
            status_fg = p.blue;
        },
        Speaking => {
            status_lbl = tr_zh(zh, "Speaking", "正在播报");
            status_bg = p.accent_soft;
            status_fg = p.blue;
        },
        Connecting => {
            status_lbl = tr_zh(zh, "Connecting", "连接中");
            status_bg = p.chip;
            status_fg = p.muted;
        },
        Ended => {
            status_lbl = tr_zh(zh, "Ended", "已结束");
            status_bg = p.chip;
            status_fg = p.muted;
        },
    }

    let tr_fold_amt = kui::pro_phase(ui, tr_fold_phase_eid(base), m.show_transcript, 0.24, 0.20);
    let show_tr_fold = m.show_transcript || tr_fold_amt > 0.002;

    let lp_idx = last_person_turn_idx(m);
    let la_idx = last_agent_turn_idx(m);
    let empty_turn = VoiceTurn {};
    let person_words = if lp_idx >= 0 {
        render_words_row(ui, true, m.turns[lp_idx], false, m.status, zh, p)
    } else {
        render_words_row(ui, false, empty_turn, false, m.status, zh, p)
    };
    let agent_words = if la_idx >= 0 {
        render_words_row(ui, true, m.turns[la_idx], true, m.status, zh, p)
    } else {
        render_words_row(ui, false, empty_turn, true, m.status, zh, p)
    };

    // 9. Dual Audio Waveform Lanes + Proportional Silence Pause Badge + Floating Silence-Gap Tooltip
    let lat = active_latency(m);
    let total_ms_v = total_ms(lat);
    let over_budget = total_ms_v > m.budget_ms;
    let is_thinking = m.status == VoiceCallStatus.Thinking && !m.paused;
    let shimmer_u = frac_f32(m.call_accum_secs * 1.4);
    let glide_frac: f32 = if rm || m.paused {
        0.0
    } else {
        kui_ui::clamp01(m.sample_accum / SAMPLE_TICK_SECS)
    };

    let wave_canvas = render_waveform_lanes_canvas(
        m,
        ui,
        wave_w,
        WAVE_LANE_H,
        person_gain_eff,
        agent_gain_eff,
        glide_frac,
        shimmer_u,
        is_thinking,
        over_budget,
        p,
    );

    let mid_ratio: f32 = clamp(((m.pause_span_start + m.pause_span_end) as f32) * 0.5 / WAVE_BINS, 0.18, 0.82);
    let pause_fg = if over_budget {
        p.red_ink
    } else if is_thinking {
        p.blue
    } else {
        p.text
    };
    let pause_aria = fmt_pause_aria(total_ms_v, lat);

    let pause_badge = kui_ui::div(ui)
        .id_u64(pause_pill_eid(base))
        .role(kgpui::Role.Button)
        .aria_label(pause_aria)
        .expanded(m.pause_tip_open)
        .tab_index(0)
        .h(19.0)
        .px_pad(6.0)
        .rounded(5.0)
        .bg(if over_budget { p.red_soft } else { p.card })
        .hover_bg(p.chip_hover)
        .border_1()
        .border_color(if over_budget { p.red.opacity(0.45) } else { p.line_strong })
        .shadow(vsn_shadow_xs(p.dark))
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .gap(2.0)
        .cursor_pointer()
        .child(render_rolling_text(
            ui,
            pause_ms_eid(base),
            total_ms_v,
            "",
            " ms",
            11.0,
            true,
            pause_fg,
        ));

    let pause_tooltip_el, has_pause_tooltip = render_floating_pause_tooltip(
        m,
        ui,
        base,
        total_ms_v,
        lat,
        mid_ratio,
        wave_w,
        zh,
        rm,
        p,
    );

    var person_lane_lbl = kui_ui::div(ui)
        .opacity(clamp(0.55 + 0.45 * person_gain_eff, 0.55, 1.0))
        .flex_row()
        .items_center()
        .gap(6.0)
        .child(render_person_dot(ui, m.person_name, p));
    if !compact {
        person_lane_lbl = person_lane_lbl.child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .child(kui_ui::text_el(ui, m.person_name).text_size(12.0).text_color(p.text).truncate())
        );
    }

    var agent_lane_lbl = kui_ui::div(ui)
        .opacity(clamp(0.55 + 0.45 * agent_gain_eff, 0.55, 1.0))
        .flex_row()
        .items_center()
        .gap(6.0)
        .child(kui::agent_avatar(ui, agent_seed, 16.0, p.blue, agent_busy));
    if !compact {
        agent_lane_lbl = agent_lane_lbl.child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .child(kui_ui::text_el(ui, m.agent.name).text_size(12.0).text_color(p.text).truncate())
        );
    }

    let badge_left = clamp(mid_ratio * wave_w - 28.0, 0.0, max(0.0, wave_w - 56.0));
    var wave_track = kui_ui::div(ui)
        .id_u64(wave_track_eid(base))
        .relative()
        .flex_1()
        .min_w_0()
        .h(WAVE_LANE_H)
        .child(wave_canvas)
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(33.5)
                .left(badge_left)
                .child(pause_badge)
        );
    if has_pause_tooltip {
        wave_track = wave_track.child(pause_tooltip_el);
    }

    let lanes_section = kui_ui::div(ui)
        .mt(16.0)
        .w_full()
        .h(WAVE_LANE_H)
        .flex_row()
        .items_stretch()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .id_u64(lane_labels_eid(base))
                .w(label_col_w)
                .flex_none()
                .flex_col()
                .justify_between()
                .py_pad(10.0)
                .child(person_lane_lbl)
                .child(agent_lane_lbl)
        )
        .child(wave_track);

    var top_sec = kui_ui::div(ui)
        .w_full()
        .px_pad(20.0)
        .pt(16.0)
        .pb(22.0)
        .flex_col()
        .child(
            kui_ui::div(ui)
                .h(20.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::text_el(ui, turn_title)
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.strong)
                        .whitespace_nowrap()
                )
                .child(
                    kui_ui::div(ui)
                        .h(20.0)
                        .px_pad(7.0)
                        .rounded(5.0)
                        .bg(status_bg)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .child(kui::pro_swap_label(
                            ui,
                            status_swap_eid(base),
                            status_lbl,
                            12.0,
                            status_fg,
                            true,
                        ))
                )
        );

    if show_tr_fold {
        let tr_inner = kui_ui::div(ui)
            .w_full()
            .pt(12.0)
            .flex_col()
            .gap(6.0)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_start()
                    .gap(8.0)
                    .child(
                        kui_ui::div(ui)
                            .w(68.0)
                            .flex_none()
                            .h(20.0)
                            .flex_row()
                            .items_center()
                            .gap(6.0)
                            .child(render_person_dot(ui, m.person_name, p))
                            .child(
                                kui_ui::div(ui)
                                    .flex_1()
                                    .min_w_0()
                                    .child(kui_ui::text_el(ui, m.person_name).text_size(12.0).text_color(p.text).truncate())
                            )
                    )
                    .child(person_words)
            )
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_start()
                    .gap(8.0)
                    .child(
                        kui_ui::div(ui)
                            .w(68.0)
                            .flex_none()
                            .h(20.0)
                            .flex_row()
                            .items_center()
                            .gap(6.0)
                            .child(kui::agent_avatar(ui, agent_seed, 16.0, p.blue, agent_busy))
                            .child(
                                kui_ui::div(ui)
                                    .flex_1()
                                    .min_w_0()
                                    .child(kui_ui::text_el(ui, m.agent.name).text_size(12.0).text_color(p.text).truncate())
                            )
                    )
                    .child(agent_words)
            );
        top_sec = top_sec.child(kui::pro_fold(
            ui,
            tr_fold_eid(base),
            tr_fold_amt,
            68.0,
            tr_inner,
        ));
    }

    top_sec = top_sec.child(lanes_section);

    // 10. Panel 2: Stacked 5-Stage Voice-to-Voice Latency Breakdown vs Target Budget Line (1:1 Rust L1244-1420)
    let scale_max: f32 = max(1, max(m.budget_ms, total_ms_v)) * 1.12;
    let budget_ratio = kui::pro_spring_f32(
        ui,
        bud_x_eid(base),
        clamp(m.budget_ms / scale_max, 0.1, 0.98),
        0.30,
    );

    let seg_colors: kgpui::Hsla[5] = if p.dark {
        [
            kgpui::hsla(0.0, 0.0, 1.0, 0.34),
            kui_ui::rgb(0xa78bfa),
            kui_ui::rgb(0x3aa8ff),
            kui_ui::rgb(0xf472b6),
            kui_ui::rgb(0xf9a8d4),
        ]
    } else {
        [
            kgpui::hsla(0.0, 0.0, 0.0, 0.26),
            kui_ui::rgb(0x5e3ee0),
            kui_ui::rgb(0x0090fe),
            kui_ui::rgb(0xdd0674),
            kui_ui::rgb(0xf28fc0),
        ]
    };

    let raw_vals = as_array(lat);
    let seg_labels: (const u8[:])[5] = [
        tr_zh(zh, "Endpoint", "端点检测"),
        tr_zh(zh, "STT", "语音转写 STT"),
        tr_zh(zh, "LLM", "模型推理 LLM"),
        tr_zh(zh, "TTS", "语音合成 TTS"),
        tr_zh(zh, "Network", "网络传输"),
    ];

    var stacked_bar = kui_ui::div(ui)
        .id_u64(stacked_bar_eid(base))
        .relative()
        .mt(14.0)
        .w_full()
        .h(8.0)
        .rounded(4.0)
        .bg(p.subtle)
        .flex_row()
        .items_center()
        .gap(2.0);

    var si: i64 = 0;
    while si < 5 {
        let target_frac = clamp(raw_vals[si] / scale_max, 0.015, 0.95);
        let frac = kui::pro_spring_f32(ui, seg_spring_eid(base, si), target_frac, 0.34);
        let dimmed = m.has_hovered_slice && m.hovered_slice != si;
        stacked_bar = stacked_bar.child(
            kui_ui::div(ui)
                .id_u64(seg_bar_eid(base, si))
                .h_full()
                .w_pct(frac)
                .rounded(2.5)
                .bg(seg_colors[si])
                .opacity(if dimmed { 0.26 } else { 1.0 })
        );
        si += 1;
    }

    // Target latency budget vertical line positioned proportionally at `budget_ratio * actual_bar_w`
    let bud_line_left = clamp(budget_ratio * bar_w, 0.0, max(0.0, bar_w - 2.0));
    stacked_bar = stacked_bar.child(
        kui_ui::div(ui)
            .id_u64(budget_line_eid(base))
            .absolute()
            .left(bud_line_left)
            .top(-4.0)
            .h(16.0)
            .w(2.0)
            .rounded(1.0)
            .bg(if over_budget { p.red_ink } else { p.text })
    );

    let diff_ms = abs(total_ms_v - m.budget_ms);
    let budget_badge_txt = fmt_budget_badge(diff_ms, over_budget, zh);

    var legend_grid = kui_ui::div(ui)
        .mt(14.0)
        .w_full()
        .flex_row()
        .flex_wrap()
        .gap_x(14.0)
        .gap_y(6.0);

    let bud_denom: f32 = max(1, m.budget_ms);
    let tile_w: f32 = if compact { 126.0 } else { 132.0 };
    var li: i64 = 0;
    while li < 5 {
        let lbl = seg_labels[li];
        let ms_v = raw_vals[li];
        let hot = m.has_hovered_slice && m.hovered_slice == li;
        let dimmed = m.has_hovered_slice && !hot;
        let stage_ratio = kui_ui::clamp01(ms_v / bud_denom);
        legend_grid = legend_grid.child(
            kui_ui::div(ui)
                .id_u64(leg_eid(base, li))
                .role(kgpui::Role.Button)
                .aria_label(lbl)
                .tab_index(0)
                .w(tile_w)
                .px_pad(5.0)
                .py_pad(4.0)
                .rounded(6.0)
                .bg(if hot { p.hover } else { kgpui::transparent_black() })
                .opacity(if dimmed { 0.32 } else { 1.0 })
                .flex_col()
                .gap(4.0)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .justify_between()
                        .gap(6.0)
                        .child(
                            kui_ui::div(ui)
                                .flex_1()
                                .min_w_0()
                                .flex_row()
                                .items_center()
                                .gap(6.0)
                                .child(
                                    kui_ui::div(ui)
                                        .size(7.0)
                                        .flex_none()
                                        .rounded(2.0)
                                        .bg(seg_colors[li])
                                )
                                .child(
                                    kui_ui::div(ui)
                                        .flex_1()
                                        .min_w_0()
                                        .child(
                                            kui_ui::text_el(ui, lbl)
                                                .text_size(12.0)
                                                .text_color(p.text)
                                                .truncate()
                                        )
                                )
                        )
                        .child(render_rolling_text(
                            ui,
                            leg_ms_eid(base, li),
                            ms_v,
                            "",
                            " ms",
                            12.0,
                            true,
                            p.ink,
                        ))
                )
                .child(kui::pro_spring_bar_keyed(
                    ui,
                    leg_bar_eid(base, li),
                    stage_ratio,
                    seg_colors[li],
                    p.subtle,
                    3.5,
                    2.0,
                ))
        );
        li += 1;
    }

    var lat_heading_left = el_items_baseline(
        kui_ui::div(ui)
            .flex_row()
            .gap(4.0)
            .child(render_rolling_text(
                ui,
                big_ms_eid(base),
                total_ms_v,
                "",
                "",
                20.0,
                true,
                p.strong,
            ))
            .child(kui_ui::text_el(ui, "ms").text_size(12.0).text_color(p.muted).whitespace_nowrap())
    );
    if !compact {
        lat_heading_left = lat_heading_left.child(
            kui_ui::text_el(ui, fmt_v2v_subtitle(m.budget_ms, zh))
                .ml(5.0)
                .text_size(12.0)
                .text_color(p.muted)
                .whitespace_nowrap()
        );
    }

    let lat_sec = kui_ui::div(ui)
        .w_full()
        .px_pad(20.0)
        .py_pad(20.0)
        .border_t_1()
        .border_color(p.line)
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(lat_heading_left)
                .child(
                    kui_ui::div(ui)
                        .h(20.0)
                        .px_pad(7.0)
                        .rounded(5.0)
                        .bg(if over_budget { p.red_soft } else { p.green_soft })
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .child(kui::pro_swap_label(
                            ui,
                            bud_badge_swap_eid(base),
                            budget_badge_txt,
                            12.0,
                            if over_budget { p.red_ink } else { p.green_ink },
                            true,
                        ))
                )
        )
        .child(stacked_bar)
        .child(legend_grid);

    // 11. Footer stats & tactile Pause / Barge in controls (1:1 Rust L1422-1515)
    let total_call_s = floor((m.base_call_secs + m.call_accum_secs) as f64) as i64;
    let call_clock = fmt_clock(total_call_s);
    let turns_lbl = fmt_prefix_num_suffix("", turn_num, tr_zh(zh, " turns", " 轮"));
    let p50_ms = p50_latency_ms(m);

    let footer = kui_ui::div(ui)
        .w_full()
        .min_h(60.0)
        .px_pad(20.0)
        .py_pad(12.0)
        .border_t_1()
        .border_color(p.line)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(render_stat_pill_icon(
                    ui,
                    compact,
                    kui::ProIcon.Clock,
                    false,
                    kui_ui::text_el(ui, call_clock).text_size(12.0).text_color(p.text).whitespace_nowrap(),
                    p,
                ))
                .child(render_stat_pill_icon(
                    ui,
                    compact,
                    kui::ProIcon.Thread,
                    false,
                    kui_ui::text_el(ui, turns_lbl).text_size(12.0).text_color(p.text).whitespace_nowrap(),
                    p,
                ))
                .child(render_stat_pill_icon(
                    ui,
                    compact,
                    kui::ProIcon.Clock,
                    true,
                    render_rolling_text(
                        ui,
                        p50_ms_eid(base),
                        p50_ms,
                        "P50 ",
                        " ms",
                        12.0,
                        false,
                        p.text,
                    ),
                    p,
                ))
        )
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(render_action_btn(
                    ui,
                    pause_btn_eid(base),
                    pause_btn_lbl_eid(base),
                    if m.paused { tr_zh(zh, "Resume", "继续") } else { tr_zh(zh, "Pause", "暂停") },
                    if m.paused { kui::ProIcon.Play } else { kui::ProIcon.Pause },
                    kui::ProBtnStyle.Secondary,
                    p,
                ))
                .child(render_action_btn(
                    ui,
                    barge_btn_eid(base),
                    0,
                    tr_zh(zh, "Barge in", "插话打断"),
                    kui::ProIcon.Mic,
                    kui::ProBtnStyle.Primary,
                    p,
                ))
        );

    // 12. Assemble card & root region + overlay timed toast (expires cleanly under `rm`)
    let card = kui_ui::div(ui)
        .id_u64(card_eid(base))
        .w_full()
        .max_w(CARD_MAX_W)
        .rounded(10.0)
        .bg(p.card)
        .border_1()
        .border_color(p.line)
        .shadow(vsn_card_shadow(p.dark))
        .flex_col()
        .child(head)
        .child(top_sec)
        .child(lat_sec)
        .child(footer);

    var root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Region)
        .aria_label(root_aria)
        .relative()
        .w_full()
        .min_w_0()
        .flex_row()
        .justify_center()
        .child(card);

    if m.has_toast && m.toast_msg.len > 0 {
        let toast_el = kui::pro_timed_toast(ui, toast_eid(base), m.toast_timer, m.toast_msg).overlay();
        let hover_on_toast = m.toast_timer.hover_start >= 0.0;
        let toast_age = max(
            0.0,
            (if hover_on_toast { m.toast_timer.hover_start } else { now })
                - m.toast_timer.started
                - m.toast_timer.paused,
        );
        if toast_age >= TOAST_LIFETIME_SECS {
            m.has_toast = false;
        } else {
            root = root.child(toast_el);
        }
    }

    root
}

// Backwards-compatible alternate argument-order overload.
fn render(ui: kui_ui::Ui&, m: VoiceSession&) -> kui_ui::El {
    render(m, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: VoiceSession[16] = [VoiceSession {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("voice-session"); }
    var out: u8[..48] = [];
    out.append("voice-session-");
    out.append(fmt_int_32(slot));
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let inst .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        inst = session_new(sid);
    }
    inst.render(ui)
}
