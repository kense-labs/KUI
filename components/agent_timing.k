// AgentTiming — Hardware-logic-style timing diagram for a multi-agent run with
// continuous cubic-bezier rounded step waveforms, vertical gradient fills,
// vertical dashed hand-offs, live "now" progression, time-scrubber crosshair,
// hover/click/keyboard inspection, and floating readout popover.
// 1:1 source-level, visual, layout, motion, keyboard, responsive, and interaction
// pure-K port of upstream KUI:
//   - registry/src/components/agent_timing.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs (L959-967)

namespace kui_agent_timing;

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
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.pro_icons;
import primitives.brand_mark;
import components.pro_chrome;

// --- Layout & Capacity Constants (1:1 with agent_timing.rs) ---

const ROW_H: f32 = 64.0;
const BASELINE_Y: f32 = 52.0;
const LEVEL_THINKING: f32 = 16.0;
const LEVEL_WAITING: f32 = 25.0;
const LEVEL_TOOL: f32 = 36.0;
const GUTTER_W: f32 = 128.0;
const AXIS_H: f32 = 26.0;

const MAX_PARTICIPANTS: i64 = 32;
const MAX_SEGMENTS: i64 = 96;
const MAX_HANDOFFS: i64 = 48;
const MAX_EVENTS: i64 = 32;

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:agent_timing:slot0",  "demo:agent_timing:slot1",
    "demo:agent_timing:slot2",  "demo:agent_timing:slot3",
    "demo:agent_timing:slot4",  "demo:agent_timing:slot5",
    "demo:agent_timing:slot6",  "demo:agent_timing:slot7",
    "demo:agent_timing:slot8",  "demo:agent_timing:slot9",
    "demo:agent_timing:slot10", "demo:agent_timing:slot11",
    "demo:agent_timing:slot12", "demo:agent_timing:slot13",
    "demo:agent_timing:slot14", "demo:agent_timing:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in agent_timing.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn card_eid(base: u64) -> u64 { eid_key(base, "atg-card") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "atg-loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "atg-empty") }
fn ho_cnt_eid(base: u64) -> u64 { eid_key(base, "atg-ho-cnt") }
fn plot_eid(base: u64) -> u64 { eid_key(base, "atg-plot") }
fn scrub_alpha_eid(base: u64) -> u64 { eid_key(base, "atg-scrub-a") }
fn scrub_pill_eid(base: u64) -> u64 { eid_key(base, "atg-scrub-pill") }
fn now_pill_eid(base: u64) -> u64 { eid_key(base, "atg-now-pill") }
fn tip_pres_eid(base: u64) -> u64 { eid_key(base, "atg-tip") }
fn tip_card_eid(base: u64) -> u64 { eid_key(base, "atg-tip-card") }
fn tip_ux_eid(base: u64) -> u64 { eid_key(base, "atg-tip-ux") }
fn tip_top_eid(base: u64) -> u64 { eid_key(base, "atg-tip-top") }
fn tip_chk_eid(base: u64) -> u64 { eid_key(base, "atg-tip-chk") }

fn replay_btn_id_buf(id_s: const u8[:]) -> u8[..64] {
    buf64(str(id_s, ":atg-replay"))
}

fn replay_btn_eid(id_s: const u8[:]) -> u64 {
    kui_ui::eid_hash(replay_btn_id_buf(id_s))
}

fn who_eid(base: u64, pid: const u8[:]) -> u64 {
    eid_key(base, str("atg-who-", pid))
}

fn row_alpha_eid(base: u64, pid: const u8[:]) -> u64 {
    eid_key(base, str("atg-row-a-", pid))
}

fn seg_eid(base: u64, s_idx: i64) -> u64 {
    eid_key(base, str("atg-seg-", s_idx))
}

fn seg_alpha_eid(base: u64, s_idx: i64) -> u64 {
    eid_key(base, str("atg-seg-a-", s_idx))
}

fn seg_chk_eid(base: u64, s_idx: i64) -> u64 {
    eid_key(base, str("atg-seg-chk-", s_idx))
}

fn ho_eid(base: u64, h_idx: i64) -> u64 {
    eid_key(base, str("atg-ho-", h_idx))
}

fn ho_alpha_eid(base: u64, h_idx: i64) -> u64 {
    eid_key(base, str("atg-ho-a-", h_idx))
}

// --- UTF-8 Safe Bounded Buffer & String Helpers ---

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

fn bytes_eq(lhs: const u8[:], rhs: const u8[:]) -> bool {
    if lhs.len != rhs.len { return false; }
    var idx: i64 = 0;
    while idx < lhs.len {
        if lhs[idx] != rhs[idx] { return false; }
        idx += 1;
    }
    true
}

fn contains_ci_local(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 || needle.len > hay.len { return false; }
    var i: i64 = 0;
    let limit = hay.len - needle.len;
    while i <= limit {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            var a = hay[i + j];
            var b = needle[j];
            if a >= 'A' && a <= 'Z' { a += 32; }
            if b >= 'A' && b <= 'Z' { b += 32; }
            if a != b { ok = false; break; }
            j += 1;
        }
        if ok { return true; }
        i += 1;
    }
    false
}

// --- Public Data Types & Builders (1:1 Rust Parity) ---

// Kind of participant row in `AgentTiming`.
enum TimingParticipantKind {
    Person,
    Agent,
}

// One row participant in `AgentTiming`.
struct TimingParticipant {
    id: u8[..48] = [],
    name: u8[..64] = [],
    has_name_zh: bool = false,
    name_zh: u8[..64] = [],
    kind: TimingParticipantKind = TimingParticipantKind.Agent,
    has_color_hex: bool = false,
    color_hex: u32 = 0,
}

fn agent(id: const u8[:], name: const u8[:]) -> TimingParticipant {
    TimingParticipant {
        id: buf48(id),
        name: buf64(name),
        has_name_zh: false,
        name_zh: [],
        kind: TimingParticipantKind.Agent,
        has_color_hex: false,
        color_hex: 0,
    }
}

fn person(id: const u8[:], name: const u8[:]) -> TimingParticipant {
    TimingParticipant {
        id: buf48(id),
        name: buf64(name),
        has_name_zh: false,
        name_zh: [],
        kind: TimingParticipantKind.Person,
        has_color_hex: false,
        color_hex: 0,
    }
}

fn with_name_zh(pt: TimingParticipant, zh: const u8[:]) -> TimingParticipant {
    var out = pt;
    out.has_name_zh = zh.len > 0;
    out.name_zh = buf64(zh);
    out
}

fn with_color_hex(pt: TimingParticipant, hex: u32) -> TimingParticipant {
    var out = pt;
    out.has_color_hex = true;
    out.color_hex = hex;
    out
}

fn participant_display_name(pt: const TimingParticipant&, zh: bool) -> const u8[:] {
    if zh && pt.has_name_zh { return pt.name_zh; }
    pt.name
}

// Waveform signal level of a `TimingSegment`.
enum TimingState {
    Thinking,
    Tool,
    Waiting,
}

fn level_px(st: TimingState) -> f32 {
    match st {
        Thinking => LEVEL_THINKING,
        Waiting => LEVEL_WAITING,
        Tool => LEVEL_TOOL,
    }
}

fn badge_label(st: TimingState, ui: const kui_ui::Ui&) -> const u8[:] {
    match st {
        Thinking => kui::tr(ui, "Thinking", "思考中"),
        Tool => kui::tr(ui, "Tool call", "工具调用"),
        Waiting => kui::tr(ui, "Waiting on you", "等待您确认"),
    }
}

// One non-idle waveform step interval along a participant's signal line.
struct TimingSegment {
    has_id: bool = false,
    id: u8[..48] = [],
    who: u8[..48] = [],
    state: TimingState = TimingState.Thinking,
    start: f32 = 0.0,
    has_end: bool = false,
    end: f32 = 0.0,
    has_label: bool = false,
    label: u8[..96] = [],
    has_label_zh: bool = false,
    label_zh: u8[..96] = [],
}

fn segment(who: const u8[:], state: TimingState, start: f32) -> TimingSegment {
    TimingSegment {
        has_id: false,
        id: [],
        who: buf48(who),
        state: state,
        start: start,
        has_end: false,
        end: 0.0,
        has_label: false,
        label: [],
        has_label_zh: false,
        label_zh: [],
    }
}

fn new(who: const u8[:], state: TimingState, start: f32) -> TimingSegment {
    segment(who, state, start)
}

fn with_id(seg: TimingSegment, seg_id: const u8[:]) -> TimingSegment {
    var out = seg;
    out.has_id = seg_id.len > 0;
    out.id = buf48(seg_id);
    out
}

fn with_end(seg: TimingSegment, end_secs: f32) -> TimingSegment {
    var out = seg;
    out.has_end = true;
    out.end = end_secs;
    out
}

fn with_label(seg: TimingSegment, lbl: const u8[:]) -> TimingSegment {
    var out = seg;
    out.has_label = lbl.len > 0;
    out.label = buf96(lbl);
    out
}

fn with_label_zh(seg: TimingSegment, zh: const u8[:]) -> TimingSegment {
    var out = seg;
    out.has_label_zh = zh.len > 0;
    out.label_zh = buf96(zh);
    out
}

fn segment_display_label(seg: const TimingSegment&, zh: bool) -> const u8[:], bool {
    if seg.has_label {
        if zh && seg.has_label_zh { return seg.label_zh, true; }
        return seg.label, true;
    }
    return "", false;
}

// Vertical dashed hand-off signal between two participant rows at `at` seconds.
struct TimingHandoff {
    from: u8[..48] = [],
    to: u8[..48] = [],
    at: f32 = 0.0,
    has_label: bool = false,
    label: u8[..96] = [],
    has_label_zh: bool = false,
    label_zh: u8[..96] = [],
}

fn handoff(from: const u8[:], to: const u8[:], at: f32) -> TimingHandoff {
    TimingHandoff {
        from: buf48(from),
        to: buf48(to),
        at: at,
        has_label: false,
        label: [],
        has_label_zh: false,
        label_zh: [],
    }
}

fn new(from: const u8[:], to: const u8[:], at: f32) -> TimingHandoff {
    handoff(from, to, at)
}

fn with_label(ho: TimingHandoff, lbl: const u8[:]) -> TimingHandoff {
    var out = ho;
    out.has_label = lbl.len > 0;
    out.label = buf96(lbl);
    out
}

fn with_label_zh(ho: TimingHandoff, zh: const u8[:]) -> TimingHandoff {
    var out = ho;
    out.has_label_zh = zh.len > 0;
    out.label_zh = buf96(zh);
    out
}

fn handoff_display_label(ho: const TimingHandoff&, zh: bool) -> const u8[:], bool {
    if ho.has_label {
        if zh && ho.has_label_zh { return ho.label_zh, true; }
        return ho.label, true;
    }
    return "", false;
}

// Inspected element inside `AgentTiming` (matches Rust `Option<TimingInspection>`).
enum TimingInspection {
    None,
    Segment { index: i64 },
    Handoff { index: i64 },
}

fn inspect_none() -> TimingInspection {
    TimingInspection.None
}

fn inspect_segment(index: i64) -> TimingInspection {
    TimingInspection.Segment { index: index }
}

fn inspect_handoff(index: i64) -> TimingInspection {
    TimingInspection.Handoff { index: index }
}

fn inspection_is_some(target: TimingInspection) -> bool {
    match target {
        None => false,
        _ => true,
    }
}

fn inspection_eq(a: TimingInspection, b: TimingInspection) -> bool {
    match a {
        None => match b {
            None => true,
            _ => false,
        },
        Segment sa => match b {
            Segment sb => sa.index == sb.index,
            _ => false,
        },
        Handoff ha => match b {
            Handoff hb => ha.index == hb.index,
            _ => false,
        },
    }
}

// Typed events emitted by `AgentTiming` (exact Rust variants & payloads).
enum AgentTimingEvent {
    Inspect { target: TimingInspection },
    ReplayStarted,
}

// --- Continuous Cubic-Bezier Rounded Step Waveform Sampler (1:1 Rust Parity) ---

struct WaveformInterval {
    x0: f32 = 0.0,
    x1: f32 = 0.0,
    target_y: f32 = 0.0,
    still_open: bool = false,
}

fn push_smooth_step(
    pts: kgpui::Point[>..]&,
    x_edge: f32,
    y0: f32,
    y1: f32,
    r_half: f32,
    end_x: f32,
) {
    if abs(y1 - y0) < 0.4 {
        pts.push(kui_ui::point(x_edge, y1));
        return;
    }
    let last_x: f32 = if pts.len > 0 { pts[pts.len - 1].x } else { 0.0 };
    let x_a = max(last_x, x_edge - r_half);
    let x_b = min(end_x, x_edge + r_half);
    if x_a > last_x + 0.2 {
        pts.push(kui_ui::point(x_a, y0));
    }
    var k: i64 = 1;
    while k <= 8 {
        let u: f32 = k / 8.0;
        let inv = 1.0 - u;
        let bx = inv * inv * inv * x_a
            + 3.0 * inv * inv * u * x_edge
            + 3.0 * inv * u * u * x_edge
            + u * u * u * x_b;
        let by = inv * inv * inv * y0
            + 3.0 * inv * inv * u * y0
            + 3.0 * inv * u * u * y1
            + u * u * u * y1;
        pts.push(kui_ui::point(bx, by));
        k += 1;
    }
}

// Sample a continuous rounded step-waveform polyline `(x_px, y_px)` across `[0.0 ..= max_x]` for one row.
fn build_row_waveform_points(
    segments: const TimingSegment[:],
    now_secs: f32,
    duration_secs: f32,
    plot_w: f32,
    row_top: f32,
) -> kgpui::Point[>..] {
    var pts: kgpui::Point[>..] = [];
    let dur = max(0.1, duration_secs);
    let end_x = kui_ui::clamp01(now_secs / dur) * plot_w;
    let base_y = row_top + BASELINE_Y;
    if end_x <= 0.5 {
        pts.push(kui_ui::point(0.0, base_y));
        pts.push(kui_ui::point(max(0.5, end_x), base_y));
        return pts;
    }

    // Collect sorted active intervals clipped to `[0.0 .. now_secs]`.
    var intervals: WaveformInterval[>..] = [];
    var si: i64 = 0;
    while si < segments.len {
        let seg .= segments[si];
        if seg.start < now_secs - 0.01 {
            let s0 = max(0.0, seg.start);
            let raw_end = if seg.has_end { seg.end } else { now_secs };
            let s1 = min(raw_end, now_secs);
            let still_open = !seg.has_end || seg.end > now_secs - 0.005;
            let x0 = kui_ui::clamp01(s0 / dur) * plot_w;
            let x1 = max(x0 + 1.0, kui_ui::clamp01(s1 / dur) * plot_w);
            intervals.push(WaveformInterval {
                x0: x0,
                x1: x1,
                target_y: base_y - level_px(seg.state),
                still_open: still_open,
            });
        }
        si += 1;
    }

    // Stable insertion sort by `x0` ascending.
    var ii: i64 = 1;
    while ii < intervals.len {
        let key = intervals[ii];
        var j = ii - 1;
        while j >= 0 && intervals[j].x0 > key.x0 {
            intervals[j + 1] = intervals[j];
            j -= 1;
        }
        intervals[j + 1] = key;
        ii += 1;
    }

    let ramp: f32 = 3.2;
    var cur_x: f32 = 0.0;
    var cur_y: f32 = base_y;
    pts.push(kui_ui::point(0.0, base_y));

    var idx: i64 = 0;
    while idx < intervals.len {
        let iv = intervals[idx];
        // Return to baseline first if there is an idle gap since previous interval.
        if iv.x0 > cur_x + 1.5 && abs(cur_y - base_y) > 0.4 {
            push_smooth_step(pts, cur_x, cur_y, base_y, ramp, end_x);
            cur_y = base_y;
        }
        // Step from `cur_y` to `target_y` at `x0`.
        push_smooth_step(pts, iv.x0, cur_y, iv.target_y, ramp, end_x);
        cur_y = iv.target_y;
        cur_x = min(iv.x1, end_x);

        let next_touches = (idx + 1 < intervals.len) && abs(intervals[idx + 1].x0 - iv.x1) <= 2.0;
        if next_touches {
            // Stay at `cur_y` until next interval smoothly steps at `nx0`.
            let last_x: f32 = if pts.len > 0 { pts[pts.len - 1].x } else { cur_x };
            let hold_to = max(last_x, cur_x - ramp);
            if hold_to > last_x + 0.2 {
                pts.push(kui_ui::point(hold_to, cur_y));
            }
        } else if iv.still_open && abs(end_x - cur_x) <= 1.5 {
            // Still running right on the `now` line: hold high level all the way to `end_x`.
            pts.push(kui_ui::point(end_x, cur_y));
            cur_x = end_x;
        } else {
            // Step back down to baseline at `cur_x`.
            push_smooth_step(pts, cur_x, cur_y, base_y, ramp, end_x);
            cur_y = base_y;
        }
        idx += 1;
    }

    let final_last_x: f32 = if pts.len > 0 { pts[pts.len - 1].x } else { 0.0 };
    if end_x > final_last_x + 0.2 {
        pts.push(kui_ui::point(end_x, cur_y));
    }
    pts
}

// --- Formatters, Palette Colors & Avatar Seed Helpers (1:1 Rust Parity) ---

fn format_secs_axis(secs: f32) -> u8[..16] {
    var out: u8[..16] = [];
    let clamped = max(0.0, secs);
    let total_s: i64 = floor((clamped as f64) + 0.5) as i64;
    let mins = total_s / 60;
    let rem = total_s % 60;
    if rem < 10 {
        out.append(str(mins, ":0", rem));
    } else {
        out.append(str(mins, ":", rem));
    }
    out
}

fn format_sec_mmss(secs: f32) -> u8[..16] {
    format_secs_axis(secs)
}

fn format_secs_tenths(secs: f32) -> u8[..16] {
    var out: u8[..16] = [];
    let clamped = max(0.0, secs);
    let tenths: i64 = floor((clamped as f64) * 10.0 + 0.5) as i64;
    out.append(str(tenths / 10, ".", tenths % 10, "s"));
    out
}

fn participant_palette_color(agent_idx: i64, part: const TimingParticipant&, p: kui::ProPalette) -> kgpui::Hsla {
    if part.has_color_hex {
        return kui_ui::rgb(part.color_hex);
    }
    if part.kind == TimingParticipantKind.Person {
        return p.ink;
    }
    let rem = ((agent_idx % 6) + 6) % 6;
    match rem {
        0 => p.blue,
        1 => p.purple,
        2 => p.teal,
        3 => p.green,
        4 => p.pink,
        _ => p.orange,
    }
}

fn timing_avatar_seed(part: const TimingParticipant&) -> const u8[:] {
    var combined: u8[..128] = [];
    let id_n = utf8_clip(part.id, 48);
    if id_n > 0 { combined.append(part.id[0..id_n]); }
    combined.push(' ');
    let name_n = utf8_clip(part.name, 64);
    if name_n > 0 { combined.append(part.name[0..name_n]); }

    if contains_ci_local(combined, "claude")
        || contains_ci_local(combined, "lead")
        || contains_ci_local(combined, "doc")
        || contains_ci_local(combined, "write")
        || contains_ci_local(combined, "plan")
    {
        return "claude";
    }
    if contains_ci_local(combined, "gemini")
        || contains_ci_local(combined, "review")
        || contains_ci_local(combined, "audit")
        || contains_ci_local(combined, "ops")
    {
        return "gemini";
    }
    if contains_ci_local(combined, "deepseek") { return "deepseek"; }
    if contains_ci_local(combined, "mistral") { return "mistral"; }
    if contains_ci_local(combined, "qwen") { return "qwen"; }
    "gpt"
}

fn render_timing_participant_mark(
    ui: kui_ui::Ui&,
    part: const TimingParticipant&,
    color: kgpui::Hsla,
    busy_anim: bool,
) -> kui_ui::El {
    if part.kind == TimingParticipantKind.Person {
        return kui::pro_person_avatar(ui, part.name, 20.0, true, kui::ProPresence.Hidden);
    }
    kui::agent_avatar(ui, timing_avatar_seed(part), 20.0, color, busy_anim)
}

fn pro_card_shadow_token(dark: bool) -> kgpui::BoxShadow {
    if dark {
        return kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0);
    }
    kui_ui::box_shadow(kgpui::black().opacity(0.045), kui_ui::point(0.0, 4.0), 12.0, -2.0)
}

fn find_participant_idx(participants: const TimingParticipant[:], target_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < participants.len {
        if bytes_eq(participants[idx].id, target_id) {
            return idx;
        }
        idx += 1;
    }
    -1
}

// --- Default Dataset (1:1 Rust Parity — exact strings, timestamps & bilingual labels) ---

fn default_timing_participants() -> TimingParticipant[..32] {
    var out: TimingParticipant[..32] = [];
    out.push(person("you", "You").with_name_zh("您"));
    out.push(agent("lead", "Lead").with_name_zh("主控"));
    out.push(agent("coder", "Coder").with_name_zh("编码"));
    out.push(agent("tester", "Tester").with_name_zh("测试"));
    out.push(agent("reviewer", "Reviewer").with_name_zh("审查"));
    out.push(agent("docs", "Docs").with_name_zh("文档"));
    out
}

fn default_timing_segments() -> TimingSegment[..96] {
    var out: TimingSegment[..96] = [];
    out.push(
        segment("you", TimingState.Thinking, 0.2)
            .with_end(2.0)
            .with_label("Prompt: negative cart total")
            .with_label_zh("提问：负数购物车总额缺陷"),
    );
    out.push(
        segment("lead", TimingState.Thinking, 2.0)
            .with_end(3.8)
            .with_label("Plan reproduction & patch")
            .with_label_zh("规划复现与修补方案"),
    );
    out.push(
        segment("lead", TimingState.Tool, 3.8)
            .with_end(10.0)
            .with_label("search_code"),
    );
    out.push(
        segment("coder", TimingState.Thinking, 10.0)
            .with_end(12.2)
            .with_label("Inspect coupon rounding")
            .with_label_zh("排查优惠券舍入逻辑"),
    );
    out.push(
        segment("coder", TimingState.Tool, 12.2)
            .with_end(18.6)
            .with_label("edit_file"),
    );
    out.push(
        segment("tester", TimingState.Tool, 18.6)
            .with_end(22.6)
            .with_label("vitest"),
    );
    out.push(
        segment("coder", TimingState.Tool, 22.6)
            .with_end(28.6)
            .with_label("apply_patch"),
    );
    out.push(
        segment("lead", TimingState.Thinking, 28.6)
            .with_end(29.4)
            .with_label("Summarize diff")
            .with_label_zh("汇总变更差异"),
    );
    // Dashed amber step waiting on user
    out.push(
        segment("lead", TimingState.Waiting, 29.4)
            .with_label("Approve hotfix PR #419")
            .with_label_zh("请批准热修复 PR #419"),
    );
    // Parallel running steps at `now`
    out.push(segment("tester", TimingState.Tool, 27.6).with_label("playwright"));
    out.push(
        segment("reviewer", TimingState.Thinking, 28.6)
            .with_end(30.4)
            .with_label("Audit negative floor")
            .with_label_zh("审计下界保护"),
    );
    out.push(segment("reviewer", TimingState.Tool, 30.4).with_label("gh_diff"));
    out.push(
        segment("docs", TimingState.Thinking, 31.0)
            .with_label("Draft changelog")
            .with_label_zh("起草变更日志"),
    );
    out
}

fn default_timing_handoffs() -> TimingHandoff[..48] {
    var out: TimingHandoff[..48] = [];
    out.push(
        handoff("you", "lead", 2.0)
            .with_label("Fix the cart total bug")
            .with_label_zh("修复购物车金额为负的缺陷"),
    );
    out.push(
        handoff("lead", "coder", 10.0)
            .with_label("Clamp subtotal in cart.ts")
            .with_label_zh("在 cart.ts 中限制小计下界"),
    );
    out.push(
        handoff("coder", "tester", 18.6)
            .with_label("Run unit suite on cart.ts")
            .with_label_zh("对 cart.ts 运行单元测试"),
    );
    out.push(
        handoff("tester", "coder", 22.6)
            .with_label("1 edge case failed on stacked coupons")
            .with_label_zh("叠加优惠券场景 1 项用例失败"),
    );
    out.push(
        handoff("coder", "reviewer", 28.6)
            .with_label("Review updated guard")
            .with_label_zh("审查更新后的守卫逻辑"),
    );
    out.push(
        handoff("lead", "you", 29.4)
            .with_label("Ready to merge PR #419?")
            .with_label_zh("确认合并 PR #419？"),
    );
    out
}

// --- Primary Component State, Builders & Domain Mutators ---

struct AgentTiming {
    id_buf: u8[..48] = [],
    has_title: bool = true,
    title_buf: u8[..96] = [],
    participants: TimingParticipant[..32] = [],
    segments: TimingSegment[..96] = [],
    handoffs: TimingHandoff[..48] = [],
    duration_secs: f32 = 40.0,
    base_now_secs: f32 = 35.6,
    live: bool = true,
    replay_mode: bool = false,
    inspected: TimingInspection = TimingInspection.None,
    last_inspected: TimingInspection = TimingInspection.None,
    inspected_pinned: bool = false,
    prev_hovered_target: TimingInspection = TimingInspection.None,
    has_hovered_who: bool = false,
    hovered_who: u8[..48] = [],
    has_scrubber: bool = false,
    scrubber_frac: f32 = 0.5,
    scrubber_slide: kui_ui::Slide = kui_ui::slide_snappy(0.5),
    has_started_at: bool = false,
    started_at: f64 = 0.0,
    loading: bool = false,
    empty: bool = false,
    measured_plot_w: f32 = 618.0,
    event_log: AgentTimingEvent[..32] = [],
}

// Create an `AgentTiming` logic diagram on `"Fix the cart total"` across 6 participants.
fn new(id: const u8[:] = "agent-timing") -> AgentTiming {
    let safe_id: const u8[:] = if id.len > 0 { id } else { "agent-timing" };
    AgentTiming {
        id_buf: buf48(safe_id),
        has_title: true,
        title_buf: buf96("Fix the cart total"),
        participants: default_timing_participants(),
        segments: default_timing_segments(),
        handoffs: default_timing_handoffs(),
        duration_secs: 40.0,
        base_now_secs: 35.6,
        live: true,
        replay_mode: false,
        inspected: TimingInspection.None,
        last_inspected: TimingInspection.None,
        inspected_pinned: false,
        prev_hovered_target: TimingInspection.None,
        has_hovered_who: false,
        hovered_who: [],
        has_scrubber: false,
        scrubber_frac: 0.5,
        scrubber_slide: kui_ui::slide_snappy(0.5),
        has_started_at: true,
        started_at: kui_ui::now_secs(),
        loading: false,
        empty: false,
        measured_plot_w: 618.0,
        event_log: [],
    }
}

fn populate_default_timing(tm: AgentTiming&) {
    tm = new("agent-timing");
}

fn id_str(tm: const AgentTiming&) -> const u8[:] {
    if tm.id_buf.len > 0 { return tm.id_buf; }
    "agent-timing"
}

fn with_title(tm: AgentTiming, title: const u8[:]) -> AgentTiming {
    var out = tm;
    out.has_title = title.len > 0;
    out.title_buf = buf96(title);
    out
}

fn with_participants(tm: AgentTiming, items: const TimingParticipant[:]) -> AgentTiming {
    var out = tm;
    out.participants.resize(0);
    var idx: i64 = 0;
    while idx < items.len && out.participants.len < MAX_PARTICIPANTS {
        out.participants.push(items[idx]);
        idx += 1;
    }
    out
}

fn with_segments(tm: AgentTiming, items: const TimingSegment[:]) -> AgentTiming {
    var out = tm;
    out.segments.resize(0);
    var idx: i64 = 0;
    while idx < items.len && out.segments.len < MAX_SEGMENTS {
        out.segments.push(items[idx]);
        idx += 1;
    }
    out
}

fn with_handoffs(tm: AgentTiming, items: const TimingHandoff[:]) -> AgentTiming {
    var out = tm;
    out.handoffs.resize(0);
    var idx: i64 = 0;
    while idx < items.len && out.handoffs.len < MAX_HANDOFFS {
        out.handoffs.push(items[idx]);
        idx += 1;
    }
    out
}

fn with_now(tm: AgentTiming, now_secs: f32) -> AgentTiming {
    var out = tm;
    out.base_now_secs = max(0.0, now_secs);
    out.replay_mode = false;
    out
}

fn with_duration(tm: AgentTiming, duration_secs: f32) -> AgentTiming {
    var out = tm;
    out.duration_secs = max(5.0, duration_secs);
    out
}

fn with_live(tm: AgentTiming, live: bool) -> AgentTiming {
    var out = tm;
    out.live = live;
    out
}

fn with_loading(tm: AgentTiming, loading: bool) -> AgentTiming {
    var out = tm;
    out.loading = loading;
    out
}

fn with_empty(tm: AgentTiming, empty: bool) -> AgentTiming {
    var out = tm;
    out.empty = empty;
    out
}

fn push_event(tm: AgentTiming&, ev: AgentTimingEvent) {
    if tm.event_log.len >= MAX_EVENTS {
        var idx: i64 = 1;
        while idx < tm.event_log.len {
            tm.event_log[idx - 1] = tm.event_log[idx];
            idx += 1;
        }
        tm.event_log.resize(MAX_EVENTS - 1);
    }
    tm.event_log.push(ev);
}

fn events(tm: const AgentTiming&) -> const AgentTimingEvent[:] {
    tm.event_log
}

fn clear_events(tm: AgentTiming&) {
    tm.event_log.resize(0);
}

fn drain_events(tm: AgentTiming&) -> AgentTimingEvent[>..] {
    var out: AgentTimingEvent[>..] = [];
    var idx: i64 = 0;
    while idx < tm.event_log.len {
        out.push(tm.event_log[idx]);
        idx += 1;
    }
    tm.event_log.resize(0);
    out
}

// Current simulated `now` in seconds (exact Rust formula: 5.0 s/s replay, 0.65 s/s live).
fn current_now_secs(tm: const AgentTiming&, reduced: bool) -> f32 {
    let dur = max(1.0, tm.duration_secs);
    let elapsed: f32 = if tm.has_started_at {
        max(0.0, (kui_ui::now_secs() - tm.started_at) as f32)
    } else {
        0.0
    };
    if tm.replay_mode && !reduced {
        return min(dur, elapsed * 5.0);
    }
    if tm.live && !reduced {
        return min(dur, tm.base_now_secs + elapsed * 0.65);
    }
    min(dur, tm.base_now_secs)
}

// Set or clear the inspected step/handoff readout card.
fn set_inspected(tm: AgentTiming&, target: TimingInspection) {
    if !inspection_eq(tm.inspected, target) {
        if inspection_is_some(target) {
            tm.last_inspected = target;
        }
        tm.inspected = target;
        push_event(tm, AgentTimingEvent.Inspect { target: target });
    }
}

// Replay the timing diagram from `0:00`.
fn replay(tm: AgentTiming&) {
    tm.replay_mode = true;
    tm.live = true;
    tm.inspected = TimingInspection.None;
    tm.inspected_pinned = false;
    tm.started_at = kui_ui::now_secs();
    tm.has_started_at = true;
    push_event(tm, AgentTimingEvent.ReplayStarted);
}

// --- Vector Canvas Drawing Primitives (1:1 Rust Parity) ---

fn paint_timing_disc(
    dl: kui_ui::DrawList&,
    cx: f32,
    cy: f32,
    radius: f32,
    fill_c: kgpui::Hsla,
    stroke_c: kgpui::Hsla,
    stroke_w: f32,
) {
    if radius <= 0.3 { return; }
    if fill_c.a > 0.001 {
        var disc = kui_ui::PathBuilder { .. };
        disc.add_circle(cx, cy, radius, 20);
        disc.fill_into(dl, fill_c);
    }
    if stroke_w > 0.1 && stroke_c.a > 0.001 {
        var ring = kui_ui::PathBuilder { .. };
        ring.add_circle(cx, cy, radius, 20);
        ring.stroke_into(dl, stroke_w, stroke_c, false);
    }
}

// Hardware-interpolated vertical linear gradient quad (`180 deg`, top_c -> bot_c).
fn emit_vgrad_quad(
    dl: kui_ui::DrawList&,
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    top_c: kgpui::Hsla,
    bot_c: kgpui::Hsla,
) {
    if x1 <= x0 || y1 <= y0 { return; }
    let tc = kui_ui::to_rgba(top_c);
    let bc = kui_ui::to_rgba(bot_c);
    let start_v = dl.begin_tris();
    dl.vertices.push(kui_ui::PathVertex { x: x0, y: y0, r: tc.r, g: tc.g, b: tc.b, a: tc.a });
    dl.vertices.push(kui_ui::PathVertex { x: x1, y: y0, r: tc.r, g: tc.g, b: tc.b, a: tc.a });
    dl.vertices.push(kui_ui::PathVertex { x: x1, y: y1, r: bc.r, g: bc.g, b: bc.b, a: bc.a });
    dl.vertices.push(kui_ui::PathVertex { x: x0, y: y0, r: tc.r, g: tc.g, b: tc.b, a: tc.a });
    dl.vertices.push(kui_ui::PathVertex { x: x1, y: y1, r: bc.r, g: bc.g, b: bc.b, a: bc.a });
    dl.vertices.push(kui_ui::PathVertex { x: x0, y: y1, r: bc.r, g: bc.g, b: bc.b, a: bc.a });
    dl.end_tris(start_v);
}

// --- Interaction & Input Processing ---

fn collect_visible_seg_indices(segments: const TimingSegment[:], now_s: f32) -> i64[>..] {
    var out: i64[>..] = [];
    var idx: i64 = 0;
    while idx < segments.len {
        if segments[idx].start <= now_s {
            out.push(idx);
        }
        idx += 1;
    }
    out
}

fn find_pos_i64(items: const i64[:], needle: i64) -> i64 {
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx] == needle { return idx; }
        idx += 1;
    }
    -1
}

fn handle_interactions(
    tm: AgentTiming&,
    ui: kui_ui::Ui&,
    base: u64,
    now_s: f32,
    rm: bool,
) {
    // 1. Replay icon button click
    if ui.was_clicked(replay_btn_eid(tm.id_str())) {
        tm.replay();
    }

    // If loading or empty, skip plot interactions
    if tm.loading || tm.empty || tm.participants.len == 0 {
        tm.has_hovered_who = false;
        tm.hovered_who.resize(0);
        tm.has_scrubber = false;
        return;
    }

    // 2. Left participant row hover tracking
    tm.has_hovered_who = false;
    tm.hovered_who.resize(0);
    var pi: i64 = 0;
    while pi < tm.participants.len {
        if ui.is_hovered(who_eid(base, tm.participants[pi].id)) {
            tm.has_hovered_who = true;
            tm.hovered_who = tm.participants[pi].id;
            break;
        }
        pi += 1;
    }

    // 3. Determine current hover target across handoffs (on top) and segments.
    //    The floating readout card is pointer-transparent (matching GPUI's stateless readout div),
    //    so hovering over the overlay falls through to the underlying handoff/segment bounds.
    let hit_tip_overlay = ui.is_hovered(tip_card_eid(base));
    var cur_hover: TimingInspection = TimingInspection.None;
    var hi: i64 = 0;
    while hi < tm.handoffs.len {
        let heid = ho_eid(base, hi);
        if ui.is_hovered(heid) || (hit_tip_overlay && ui.bounds_of(heid).contains(ui.mouse_pos)) {
            cur_hover = inspect_handoff(hi);
            break;
        }
        hi += 1;
    }
    if !inspection_is_some(cur_hover) {
        var si: i64 = 0;
        while si < tm.segments.len {
            let seid = seg_eid(base, si);
            if ui.is_hovered(seid) || (hit_tip_overlay && ui.bounds_of(seid).contains(ui.mouse_pos)) {
                cur_hover = inspect_segment(si);
                break;
            }
            si += 1;
        }
    }

    // 4. Click inspection on handoffs and segments (evaluated against pre-hover state)
    let prev_insp = tm.inspected;
    let clicked_tip_overlay = ui.was_clicked(tip_card_eid(base));
    var handled_target_click = false;

    var ch_i: i64 = 0;
    while ch_i < tm.handoffs.len {
        let heid = ho_eid(base, ch_i);
        if ui.was_clicked(heid) || (clicked_tip_overlay && ui.bounds_of(heid).contains(ui.mouse_pos)) {
            let target = inspect_handoff(ch_i);
            if inspection_eq(prev_insp, target) {
                tm.inspected_pinned = false;
                tm.set_inspected(inspect_none());
            } else {
                tm.inspected_pinned = true;
                tm.set_inspected(target);
            }
            tm.prev_hovered_target = cur_hover;
            handled_target_click = true;
            break;
        }
        ch_i += 1;
    }

    if !handled_target_click {
        var cs_i: i64 = 0;
        while cs_i < tm.segments.len {
            let seid = seg_eid(base, cs_i);
            if ui.was_clicked(seid) || (clicked_tip_overlay && ui.bounds_of(seid).contains(ui.mouse_pos)) {
                let target = inspect_segment(cs_i);
                if inspection_eq(prev_insp, target) {
                    tm.inspected_pinned = false;
                    tm.set_inspected(inspect_none());
                } else {
                    tm.inspected_pinned = true;
                    tm.set_inspected(target);
                }
                tm.prev_hovered_target = cur_hover;
                handled_target_click = true;
                break;
            }
            cs_i += 1;
        }
    }

    // 5. Hover enter/exit transitions (matches GPUI on_hover enter/leave semantics)
    if !handled_target_click && !inspection_eq(cur_hover, tm.prev_hovered_target) {
        if inspection_is_some(cur_hover) {
            tm.inspected_pinned = false;
            tm.set_inspected(cur_hover);
        } else if inspection_is_some(tm.prev_hovered_target)
            && inspection_eq(tm.inspected, tm.prev_hovered_target)
            && !tm.inspected_pinned
        {
            tm.set_inspected(inspect_none());
        }
        tm.prev_hovered_target = cur_hover;
    }

    // 6. Keyboard navigation on focused plot group (`Left`/`Right`/`Up`/`Down`/`Home`/`End`/`Return`/`Space`/`Escape`)
    let p_eid = plot_eid(base);
    let plot_focused = ui.is_focused(p_eid);
    let key_activate = ui.key_pressed_named("Return") || ui.key_pressed_named("Space");
    let key_escape = ui.key_pressed_named("Escape");

    if plot_focused {
        let vis_segs = collect_visible_seg_indices(tm.segments, now_s);
        let cur_pos: i64 = match tm.inspected {
            Segment sg => find_pos_i64(vis_segs, sg.index),
            _ => -1,
        };
        if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") {
            if vis_segs.len > 0 {
                let next_pos = if cur_pos >= 0 { min(vis_segs.len - 1, cur_pos + 1) } else { 0 };
                tm.inspected_pinned = true;
                tm.set_inspected(inspect_segment(vis_segs[next_pos]));
            }
        } else if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") {
            if vis_segs.len > 0 {
                let next_pos = if cur_pos >= 0 { max(0, cur_pos - 1) } else { vis_segs.len - 1 };
                tm.inspected_pinned = true;
                tm.set_inspected(inspect_segment(vis_segs[next_pos]));
            }
        } else if ui.key_pressed_named("Home") {
            if vis_segs.len > 0 {
                tm.inspected_pinned = true;
                tm.set_inspected(inspect_segment(vis_segs[0]));
            }
        } else if ui.key_pressed_named("End") {
            if vis_segs.len > 0 {
                tm.inspected_pinned = true;
                tm.set_inspected(inspect_segment(vis_segs[vis_segs.len - 1]));
            }
        } else if key_activate {
            if vis_segs.len > 0 {
                if inspection_is_some(tm.inspected) {
                    tm.inspected_pinned = false;
                    tm.set_inspected(inspect_none());
                } else {
                    tm.inspected_pinned = true;
                    tm.set_inspected(inspect_segment(vis_segs[0]));
                }
            }
        } else if key_escape {
            tm.inspected_pinned = false;
            tm.set_inspected(inspect_none());
        }
    } else if key_escape && inspection_is_some(tm.inspected) {
        if ui.is_focused(base) || ui.is_focused(card_eid(base)) || tm.inspected_pinned {
            tm.inspected_pinned = false;
            tm.set_inspected(inspect_none());
        }
    }

    // Clicking empty plot background dismisses a pinned inspection cleanly
    if !handled_target_click && !key_activate && ui.was_clicked(p_eid) && tm.inspected_pinned {
        tm.inspected_pinned = false;
        tm.set_inspected(inspect_none());
    }

    // 7. Time-scrubber hover tracking across measured plot bounds
    let pb = ui.bounds_of(p_eid);
    if pb.size.width > 8.0 && pb.size.height > 4.0 && pb.contains(ui.mouse_pos) {
        let frac = kui_ui::clamp01((ui.mouse_pos.x - pb.origin.x) / pb.size.width);
        tm.has_scrubber = true;
        tm.scrubber_frac = frac;
        tm.scrubber_slide.set(frac, rm);
    } else {
        tm.has_scrubber = false;
    }
}

// --- Loop-Safe Extracted Computation & UI Builders (`libtcc -O2` safe) ---

fn compute_row_colors(
    participants: const TimingParticipant[:],
    p: kui::ProPalette,
) -> kgpui::Hsla[>..] {
    var out: kgpui::Hsla[>..] = [];
    var agent_idx: i64 = 0;
    var idx: i64 = 0;
    while idx < participants.len {
        let part .= participants[idx];
        out.push(participant_palette_color(agent_idx, part, p));
        if part.kind == TimingParticipantKind.Agent {
            agent_idx += 1;
        }
        idx += 1;
    }
    out
}

fn compute_row_alphas(
    ui: kui_ui::Ui&,
    base: u64,
    participants: const TimingParticipant[:],
    segments: const TimingSegment[:],
    handoffs: const TimingHandoff[:],
    has_hovered_who: bool,
    hovered_who: const u8[:],
    inspected: TimingInspection,
) -> f32[>..] {
    var out: f32[>..] = [];
    var idx: i64 = 0;
    while idx < participants.len {
        let pid = participants[idx].id;
        var row_dim = false;
        if has_hovered_who {
            row_dim = !bytes_eq(hovered_who, pid);
        } else {
            row_dim = match inspected {
                Segment sg => sg.index >= 0 && sg.index < segments.len && !bytes_eq(segments[sg.index].who, pid),
                Handoff ho => ho.index >= 0 && ho.index < handoffs.len
                    && !bytes_eq(handoffs[ho.index].from, pid)
                    && !bytes_eq(handoffs[ho.index].to, pid),
                None => false,
            };
        }
        let ra = kui::pro_spring_f32(
            ui,
            row_alpha_eid(base, pid),
            if row_dim { 0.34 } else { 1.0 },
            0.20,
        );
        out.push(ra);
        idx += 1;
    }
    out
}

fn compute_seg_alphas(
    ui: kui_ui::Ui&,
    base: u64,
    segments: const TimingSegment[:],
    has_hovered_who: bool,
    hovered_who: const u8[:],
    inspected: TimingInspection,
) -> f32[>..] {
    var out: f32[>..] = [];
    var s_idx: i64 = 0;
    while s_idx < segments.len {
        var dim = false;
        if has_hovered_who {
            dim = !bytes_eq(hovered_who, segments[s_idx].who);
        } else if inspection_is_some(inspected) {
            dim = !inspection_eq(inspected, inspect_segment(s_idx));
        }
        let sa = kui::pro_spring_f32(
            ui,
            seg_alpha_eid(base, s_idx),
            if dim { 0.30 } else { 1.0 },
            0.20,
        );
        out.push(sa);
        s_idx += 1;
    }
    out
}

fn compute_ho_alphas(
    ui: kui_ui::Ui&,
    base: u64,
    handoffs: const TimingHandoff[:],
    has_hovered_who: bool,
    hovered_who: const u8[:],
    inspected: TimingInspection,
) -> f32[>..] {
    var out: f32[>..] = [];
    var h_idx: i64 = 0;
    while h_idx < handoffs.len {
        let ho .= handoffs[h_idx];
        var dim = false;
        if has_hovered_who {
            dim = !bytes_eq(hovered_who, ho.from) && !bytes_eq(hovered_who, ho.to);
        } else if inspection_is_some(inspected) {
            dim = !inspection_eq(inspected, inspect_handoff(h_idx));
        }
        let ha = kui::pro_spring_f32(
            ui,
            ho_alpha_eid(base, h_idx),
            if dim { 0.28 } else { 0.85 },
            0.20,
        );
        out.push(ha);
        h_idx += 1;
    }
    out
}

fn count_visible_handoffs(handoffs: const TimingHandoff[:], now_s: f32) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < handoffs.len {
        if handoffs[idx].at <= now_s {
            cnt += 1;
        }
        idx += 1;
    }
    cnt
}

fn has_active_waiting_segment(segments: const TimingSegment[:], now_s: f32) -> bool {
    var idx: i64 = 0;
    while idx < segments.len {
        let seg .= segments[idx];
        if seg.state == TimingState.Waiting
            && seg.start <= now_s
            && (!seg.has_end || seg.end > now_s - 0.01)
        {
            return true;
        }
        idx += 1;
    }
    false
}

fn has_any_open_segment(segments: const TimingSegment[:], now_s: f32) -> bool {
    var idx: i64 = 0;
    while idx < segments.len {
        let seg .= segments[idx];
        if seg.start <= now_s && (!seg.has_end || seg.end > now_s - 0.01) {
            return true;
        }
        idx += 1;
    }
    false
}

fn find_active_segment_idx(segments: const TimingSegment[:], pid: const u8[:], now_s: f32) -> i64 {
    var idx = segments.len - 1;
    while idx >= 0 {
        let seg .= segments[idx];
        if bytes_eq(seg.who, pid)
            && seg.start <= now_s
            && (!seg.has_end || seg.end > now_s - 0.01)
        {
            return idx;
        }
        idx -= 1;
    }
    -1
}

fn build_header(
    ui: kui_ui::Ui&,
    base: u64,
    id_s: const u8[:],
    title_txt: const u8[:],
    waiting_now: bool,
    visible_handoffs_count: i64,
    now_s: f32,
    narrow: bool,
    zh: bool,
    amber_c: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let handoff_unit: const u8[:] = if zh {
        "次交接"
    } else if visible_handoffs_count == 1 {
        "hand-off"
    } else {
        "hand-offs"
    };

    let shown_val, roll_dy = kui::pro_rolling_value(ui, ho_cnt_eid(base), visible_handoffs_count);
    let shown_i: i64 = floor(shown_val + 0.5) as i64;
    let cnt_str = str(shown_i);
    let clock_str = format_secs_axis(now_s);
    let replay_btn, _ = kui::pro_icon_btn(
        ui,
        replay_btn_id_buf(id_s),
        kui::ProIcon.Refresh,
        kui::tr(ui, "Replay timing diagram", "重放时序图"),
        22.0,
        false,
    );

    var right = kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(if narrow { 6.0 } else { 10.0 });

    if waiting_now {
        right = right.child(
            kui_ui::div(ui)
                .h(20.0)
                .px_pad(if narrow { 5.0 } else { 7.0 })
                .rounded(5.0)
                .bg(amber_c.opacity(0.14))
                .flex_none()
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Waiting on you", "等待您确认"))
                        .text_size(if narrow { 10.5 } else { 11.5 })
                        .font_medium()
                        .text_color(amber_c)
                        .whitespace_nowrap(),
                ),
        );
    }

    right = right
        .child(
            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(
                    kui_ui::text_el(ui, cnt_str)
                        .relative()
                        .top(roll_dy)
                        .text_size(12.0)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, handoff_unit)
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .min_w(32.0)
                .flex_none()
                .flex_row()
                .justify_end()
                .child(
                    kui_ui::text_el(ui, clock_str)
                        .text_size(12.0)
                        .font_medium()
                        .text_color(p.ink)
                        .text_right()
                        .whitespace_nowrap(),
                ),
        )
        .child(replay_btn);

    kui_ui::div(ui)
        .w_full()
        .mb(8.0)
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .child(
                    kui_ui::text_el(ui, title_txt)
                        .w_full()
                        .truncate()
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.strong),
                ),
        )
        .child(right)
}

fn build_loading_rows(
    ui: kui_ui::Ui&,
    phase: f32,
    card_inner_w: f32,
) -> kui_ui::El {
    let right_w = min(480.0, max(80.0, card_inner_w - 96.0 - 16.0));
    var skel = kui_ui::div(ui).w_full().py_pad(8.0).flex_col().gap(12.0);
    var idx: i64 = 0;
    while idx < 4 {
        let ph = phase + idx * 0.1;
        skel = skel.child(
            kui_ui::div(ui)
                .w_full()
                .h(40.0)
                .flex_row()
                .items_center()
                .gap(16.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, 96.0, 14.0, 4.0, ph).flex_none())
                .child(kui::pro_skeleton_bar_shimmer(ui, right_w, 28.0, 5.0, ph)),
        );
        idx += 1;
    }
    skel
}

fn build_names_col(
    ui: kui_ui::Ui&,
    base: u64,
    participants: const TimingParticipant[:],
    segments: const TimingSegment[:],
    row_colors: const kgpui::Hsla[:],
    row_alphas: const f32[:],
    now_s: f32,
    gutter_w: f32,
    allow_anim: bool,
    zh: bool,
    amber_c: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var col = kui_ui::div(ui)
        .w(gutter_w)
        .pr(10.0)
        .flex_none()
        .flex_col();

    var r_idx: i64 = 0;
    while r_idx < participants.len {
        let part .= participants[r_idx];
        let act_idx = find_active_segment_idx(segments, part.id, now_s);
        let is_busy = act_idx >= 0;
        let row_c = row_colors[r_idx];

        var status_buf: u8[..96] = [];
        var status_col = p.faint;
        if act_idx >= 0 {
            let seg .= segments[act_idx];
            match seg.state {
                Tool => {
                    let lbl, has_lbl = segment_display_label(seg, zh);
                    if has_lbl {
                        let n = utf8_clip(lbl, 96);
                        if n > 0 { status_buf.append(lbl[0..n]); }
                    } else {
                        let fb = kui::tr(ui, "Tool call", "工具调用");
                        status_buf.append(fb[0..utf8_clip(fb, 96)]);
                    }
                    status_col = row_c;
                },
                Waiting => {
                    let wt = kui::tr(ui, "Waiting on you", "等待您确认");
                    status_buf.append(wt[0..utf8_clip(wt, 96)]);
                    status_col = amber_c;
                },
                Thinking => {
                    let th = kui::tr(ui, "Thinking", "思考中");
                    status_buf.append(th[0..utf8_clip(th, 96)]);
                    status_col = p.text;
                },
            }
        } else {
            let idl = kui::tr(ui, "Idle", "空闲");
            status_buf.append(idl[0..utf8_clip(idl, 96)]);
        }

        let mark = render_timing_participant_mark(ui, part, row_c, is_busy && allow_anim);

        col = col.child(
            kui_ui::div(ui)
                .id_u64(who_eid(base, part.id))
                .w_full()
                .h(ROW_H)
                .pt(15.0)
                .opacity(row_alphas[r_idx])
                .flex_row()
                .items_start()
                .gap(8.0)
                .child(kui_ui::div(ui).mt(1.0).flex_none().child(mark))
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_col()
                        .child(
                            kui_ui::text_el(ui, participant_display_name(part, zh))
                                .w_full()
                                .truncate()
                                .text_size(12.5)
                                .line_height(18.0)
                                .font_medium()
                                .text_color(p.ink),
                        )
                        .child(
                            kui_ui::text_el(ui, status_buf)
                                .w_full()
                                .truncate()
                                .text_size(11.5)
                                .line_height(16.0)
                                .text_color(status_col),
                        ),
                ),
        );
        r_idx += 1;
    }
    col
}

fn build_plot_canvas(
    ui: kui_ui::Ui&,
    plot_w: f32,
    plot_h: f32,
    participants: const TimingParticipant[:],
    segments: const TimingSegment[:],
    handoffs: const TimingHandoff[:],
    row_colors: const kgpui::Hsla[:],
    row_alphas: const f32[:],
    seg_alphas: const f32[:],
    ho_alphas: const f32[:],
    now_s: f32,
    dur: f32,
    pulse_phase: f32,
    scrub_x: f32,
    scrub_alpha: f32,
    rm: bool,
    card_bg: kgpui::Hsla,
    amber_c: kgpui::Hsla,
    blue_c: kgpui::Hsla,
    grid_c: kgpui::Hsla,
    base_c: kgpui::Hsla,
    scrub_line_c: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    if plot_w <= 8.0 || plot_h <= 8.0 {
        return kui_ui::canvas_el(ui, max(1.0, plot_w), max(1.0, plot_h + 4.0), dl.vertices)
            .absolute()
            .top(0.0)
            .left(0.0);
    }

    // 1) Vertical quarter-axis grid hairlines (`1..4`) + horizontal row baselines
    var tick: i64 = 1;
    while tick < 4 {
        let gx = (tick / 4.0) * plot_w;
        var gl = kui_ui::PathBuilder { .. };
        gl.move_to(kui_ui::point(gx, 0.0));
        gl.line_to(kui_ui::point(gx, plot_h));
        gl.stroke_into(dl, 1.0, grid_c, false);
        tick += 1;
    }

    var r_base: i64 = 0;
    while r_base < participants.len {
        let by = r_base * ROW_H + BASELINE_Y;
        var bl = kui_ui::PathBuilder { .. };
        bl.move_to(kui_ui::point(0.0, by));
        bl.line_to(kui_ui::point(plot_w, by));
        bl.stroke_into(dl, 1.0, base_c, false);
        r_base += 1;
    }

    // 2) Per-segment vertical linear gradient fill (`0.20 -> 0.02`) + dashed amber signal on `Waiting`
    var s_idx: i64 = 0;
    while s_idx < segments.len {
        let seg .= segments[s_idx];
        if seg.start < now_s - 0.01 {
            let r_idx = find_participant_idx(participants, seg.who);
            if r_idx >= 0 {
                let alpha_mul = if s_idx < seg_alphas.len { seg_alphas[s_idx] } else { 1.0 };
                let s0 = max(0.0, seg.start);
                let s1 = min(if seg.has_end { seg.end } else { now_s }, now_s);
                let x0 = kui_ui::clamp01(s0 / dur) * plot_w;
                let x1 = max(x0 + 1.5, kui_ui::clamp01(s1 / dur) * plot_w);
                let by = r_idx * ROW_H + BASELINE_Y;
                let top_y = by - level_px(seg.state);
                let fill_col = if seg.state == TimingState.Waiting {
                    amber_c
                } else {
                    row_colors[r_idx]
                };

                emit_vgrad_quad(
                    dl,
                    x0,
                    top_y + 2.0,
                    x1,
                    by,
                    fill_col.opacity(0.20 * alpha_mul),
                    fill_col.opacity(0.02 * alpha_mul),
                );

                // Dashed amber signal top + vertical riser for `Waiting on you`
                if seg.state == TimingState.Waiting {
                    let w_span = x1 - x0;
                    let nd = max(1, ceil(w_span / 6.0) as i64);
                    var d_i: i64 = 0;
                    while d_i < nd {
                        let sx = x0 + d_i * 6.0;
                        let ex = min(x1, sx + 3.2);
                        if ex > sx {
                            var dpb = kui_ui::PathBuilder { .. };
                            dpb.move_to(kui_ui::point(sx, top_y));
                            dpb.line_to(kui_ui::point(ex, top_y));
                            dpb.stroke_into(dl, 1.6, amber_c.opacity(alpha_mul), false);
                        }
                        d_i += 1;
                    }
                    var rise = kui_ui::PathBuilder { .. };
                    rise.move_to(kui_ui::point(x0, by));
                    rise.line_to(kui_ui::point(x0, top_y));
                    rise.stroke_into(dl, 1.5, amber_c.opacity(0.75 * alpha_mul), false);
                }
            }
        }
        s_idx += 1;
    }

    // 3) Continuous cubic-bezier rounded step-waveform per participant row + pulsing dot on `now`
    var row_i: i64 = 0;
    while row_i < participants.len {
        let part .= participants[row_i];
        var row_segs: TimingSegment[>..] = [];
        var f_i: i64 = 0;
        while f_i < segments.len {
            let sg .= segments[f_i];
            if bytes_eq(sg.who, part.id) && sg.state != TimingState.Waiting {
                row_segs.push(sg);
            }
            f_i += 1;
        }
        let row_top = row_i * ROW_H;
        let wf_pts = build_row_waveform_points(row_segs, now_s, dur, plot_w, row_top);
        let row_a = if row_i < row_alphas.len { row_alphas[row_i] } else { 1.0 };
        let stroke_c = row_colors[row_i].opacity(0.92 * row_a);

        if wf_pts.len >= 2 {
            var wf_pb = kui_ui::PathBuilder { .. };
            var p_i: i64 = 0;
            while p_i < wf_pts.len {
                let pt = wf_pts[p_i];
                if p_i == 0 {
                    wf_pb.move_to(pt);
                } else {
                    wf_pb.line_to(pt);
                }
                p_i += 1;
            }
            wf_pb.stroke_into(dl, 1.6, stroke_c, false);
        }

        // Pulsing dot on `"now"` for any active open segment on this row
        let open_idx = find_active_segment_idx(segments, part.id, now_s);
        if open_idx >= 0 {
            let open_seg .= segments[open_idx];
            let dot_x = kui_ui::clamp01(now_s / dur) * plot_w;
            let dot_y = row_top + BASELINE_Y - level_px(open_seg.state);
            let dot_c = if open_seg.state == TimingState.Waiting {
                amber_c
            } else {
                row_colors[row_i]
            };
            if !rm {
                let pr = 3.2 + 7.5 * kui::pro_ease(pulse_phase);
                let pa = (1.0 - pulse_phase) * 0.42;
                paint_timing_disc(dl, dot_x, dot_y, pr, dot_c.opacity(pa), kgpui::transparent_black(), 0.0);
            }
            paint_timing_disc(dl, dot_x, dot_y, 3.3, dot_c, card_bg, 1.5);
        }
        row_i += 1;
    }

    // 4) Vertical dashed hand-off connectors starting at `BASELINE_Y` + hollow landing dots
    var h_idx: i64 = 0;
    while h_idx < handoffs.len {
        let ho .= handoffs[h_idx];
        if ho.at <= now_s {
            let r_from = find_participant_idx(participants, ho.from);
            let r_to = find_participant_idx(participants, ho.to);
            if r_from >= 0 && r_to >= 0 {
                let ho_a = if h_idx < ho_alphas.len { ho_alphas[h_idx] } else { 0.72 };
                let draw_t: f32 = if rm {
                    1.0
                } else {
                    kui::pro_ease(kui_ui::clamp01((now_s - ho.at) / 0.35))
                };
                let hx = kui_ui::clamp01(ho.at / dur) * plot_w;
                let y0 = r_from * ROW_H + BASELINE_Y;
                let y1_full = r_to * ROW_H + BASELINE_Y;
                let y1 = y0 + (y1_full - y0) * draw_t;
                let hc = row_colors[r_from].opacity(ho_a);

                let dist = abs(y1 - y0);
                let dir: f32 = if y1 >= y0 { 1.0 } else { -1.0 };
                let nd = max(1, ceil(dist / 6.0) as i64);
                var d_i: i64 = 0;
                while d_i < nd {
                    let s_off = d_i * 6.0;
                    let e_off = min(dist, s_off + 3.0);
                    if e_off > s_off {
                        var hpb = kui_ui::PathBuilder { .. };
                        hpb.move_to(kui_ui::point(hx, y0 + dir * s_off));
                        hpb.line_to(kui_ui::point(hx, y0 + dir * e_off));
                        hpb.stroke_into(dl, 1.15, hc, false);
                    }
                    d_i += 1;
                }
                if draw_t >= 0.85 {
                    paint_timing_disc(
                        dl,
                        hx,
                        y1_full,
                        2.6,
                        card_bg,
                        row_colors[r_from].opacity(min(0.95, ho_a * 1.15)),
                        1.35,
                    );
                }
            }
        }
        h_idx += 1;
    }

    // 5) Smooth `Slide::snappy` time-scrubber crosshair on hover
    if scrub_alpha > 0.01 {
        let sx = scrub_x * plot_w;
        var spb = kui_ui::PathBuilder { .. };
        spb.move_to(kui_ui::point(sx, 0.0));
        spb.line_to(kui_ui::point(sx, plot_h + 4.0));
        spb.stroke_into(dl, 1.0, scrub_line_c.opacity(scrub_line_c.a * scrub_alpha), false);
    }

    // 6) Vertical `"now"` line
    let nx = kui_ui::clamp01(now_s / dur) * plot_w;
    var now_pb = kui_ui::PathBuilder { .. };
    now_pb.move_to(kui_ui::point(nx, 0.0));
    now_pb.line_to(kui_ui::point(nx, plot_h + 4.0));
    now_pb.stroke_into(dl, 1.0, blue_c.opacity(0.55), false);

    kui_ui::canvas_el(ui, plot_w, plot_h + 4.0, dl.vertices)
        .absolute()
        .top(0.0)
        .left(0.0)
}

fn append_segment_hitboxes(
    plot_in: kui_ui::El,
    ui: kui_ui::Ui&,
    base: u64,
    participants: const TimingParticipant[:],
    segments: const TimingSegment[:],
    row_colors: const kgpui::Hsla[:],
    seg_alphas: const f32[:],
    now_s: f32,
    dur: f32,
    plot_w: f32,
    zh: bool,
    amber_c: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var plot = plot_in;
    var s_idx: i64 = 0;
    while s_idx < segments.len {
        let seg .= segments[s_idx];
        if seg.start < now_s - 0.01 {
            let r_idx = find_participant_idx(participants, seg.who);
            if r_idx >= 0 {
                let s0 = max(0.0, seg.start);
                let s1 = min(if seg.has_end { seg.end } else { now_s }, now_s);
                let seg_finished = seg.has_end && seg.end <= now_s;
                let left_f = kui_ui::clampf(s0 / dur, 0.0, 0.99);
                let width_f = kui_ui::clampf(max(0.4, s1 - s0) / dur, 0.015, 1.0 - left_f);
                let step_h = level_px(seg.state);
                let top_px = r_idx * ROW_H + BASELINE_Y - step_h;
                let row_c = row_colors[r_idx];
                let seg_a = if s_idx < seg_alphas.len { seg_alphas[s_idx] } else { 1.0 };

                var inline_buf: u8[..96] = [];
                if width_f >= 0.085 {
                    match seg.state {
                        Tool => {
                            let lbl, ok = segment_display_label(seg, zh);
                            if ok {
                                let n = utf8_clip(lbl, 96);
                                if n > 0 { inline_buf.append(lbl[0..n]); }
                            }
                        },
                        Waiting => {
                            let wt = kui::tr(ui, "Waiting on you", "等待您确认");
                            inline_buf.append(wt[0..utf8_clip(wt, 96)]);
                        },
                        Thinking => {
                            if width_f >= 0.14 {
                                let lbl, ok = segment_display_label(seg, zh);
                                if ok {
                                    let n = utf8_clip(lbl, 96);
                                    if n > 0 { inline_buf.append(lbl[0..n]); }
                                }
                            }
                        },
                    }
                }

                let lbl_color = match seg.state {
                    Tool => row_c,
                    Waiting => amber_c,
                    Thinking => p.text,
                };

                var hit = kui_ui::div(ui)
                    .id_u64(seg_eid(base, s_idx))
                    .absolute()
                    .left(left_f * plot_w)
                    .w(width_f * plot_w)
                    .top(top_px)
                    .h(step_h)
                    .px_pad(4.0)
                    .pt(4.0)
                    .opacity(seg_a)
                    .overflow_hidden()
                    .cursor_pointer();

                if inline_buf.len > 0 {
                    var row = kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .gap(3.0)
                        .min_w_0();
                    if seg_finished && width_f >= 0.17 {
                        row = row.child(kui::pro_check_draw(
                            ui,
                            seg_chk_eid(base, s_idx),
                            true,
                            11.5,
                            false,
                            p.green_ink,
                        ));
                    }
                    var lbl_el = kui_ui::text_el(ui, inline_buf)
                        .min_w_0()
                        .flex_1()
                        .truncate()
                        .text_size(10.5)
                        .line_height(15.0)
                        .text_color(lbl_color);
                    if seg.state != TimingState.Thinking {
                        lbl_el = lbl_el.font_medium();
                    }
                    row = row.child(lbl_el);
                    hit = hit.child(row);
                }

                plot = plot.child(hit);
            }
        }
        s_idx += 1;
    }
    plot
}

fn append_handoff_hitboxes(
    plot_in: kui_ui::El,
    ui: kui_ui::Ui&,
    base: u64,
    participants: const TimingParticipant[:],
    handoffs: const TimingHandoff[:],
    now_s: f32,
    dur: f32,
    plot_w: f32,
) -> kui_ui::El {
    var plot = plot_in;
    var h_idx: i64 = 0;
    while h_idx < handoffs.len {
        let ho .= handoffs[h_idx];
        if ho.at <= now_s {
            let r_from = find_participant_idx(participants, ho.from);
            let r_to = find_participant_idx(participants, ho.to);
            if r_from >= 0 && r_to >= 0 {
                let r_min = min(r_from, r_to);
                let r_max = max(r_from, r_to);
                let y_min = r_min * ROW_H + BASELINE_Y - 4.0;
                let y_max = r_max * ROW_H + BASELINE_Y + 4.0;
                let x_frac = kui_ui::clampf(ho.at / dur, 0.01, 0.99);

                plot = plot.child(
                    kui_ui::div(ui)
                        .id_u64(ho_eid(base, h_idx))
                        .absolute()
                        .left(x_frac * plot_w - 5.0)
                        .w(10.0)
                        .top(y_min)
                        .h(max(12.0, y_max - y_min))
                        .cursor_pointer(),
                );
            }
        }
        h_idx += 1;
    }
    plot
}

fn build_inspection_popover(
    ui: kui_ui::Ui&,
    base: u64,
    tm: const AgentTiming&,
    row_colors: const kgpui::Hsla[:],
    now_s: f32,
    dur: f32,
    plot_w: f32,
    plot_h: f32,
    zh: bool,
    card_bg: kgpui::Hsla,
    amber_c: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El, bool {
    let tip_open = inspection_is_some(tm.inspected);
    let pop_amt = kui::pro_phase(ui, tip_pres_eid(base), tip_open, 0.20, 0.15);
    let tip_target = if tip_open { tm.inspected } else { tm.last_inspected };

    if (!tip_open && pop_amt <= 0.003) || !inspection_is_some(tip_target) {
        return kui_ui::div(ui), false;
    }
    let vis_alpha: f32 = if tip_open && pop_amt < 0.02 { 0.02 } else { pop_amt };

    var has_data = false;
    var head_buf: u8[..160] = [];
    var badge_txt: const u8[:] = "";
    var col = p.blue;
    var body_buf: u8[..128] = [];
    var meta_buf: u8[..128] = [];
    var ux: f32 = 0.0;
    var r_i: i64 = 0;
    var show_done_chk = false;

    match tip_target {
        Segment sg => {
            if sg.index >= 0 && sg.index < tm.segments.len {
                let seg .= tm.segments[sg.index];
                let row_idx = find_participant_idx(tm.participants, seg.who);
                if row_idx >= 0 {
                    has_data = true;
                    head_buf.append(participant_display_name(tm.participants[row_idx], zh));
                    badge_txt = badge_label(seg.state, ui);
                    col = if seg.state == TimingState.Waiting { amber_c } else { row_colors[row_idx] };
                    let lbl, ok = segment_display_label(seg, zh);
                    if ok { body_buf.append(lbl); } else { body_buf.append(badge_txt); }

                    let end_v = min(if seg.has_end { seg.end } else { now_s }, now_s);
                    let took = max(0.0, end_v - seg.start);
                    let is_done_seg = seg.has_end && seg.end <= now_s;
                    if is_done_seg {
                        meta_buf.append(str(
                            format_secs_axis(seg.start),
                            " – ",
                            format_secs_axis(end_v),
                            " · ",
                            format_secs_tenths(took),
                        ));
                    } else {
                        meta_buf.append(str(
                            format_secs_axis(seg.start),
                            " – ",
                            kui::tr(ui, "now", "此刻"),
                            " · ",
                            format_secs_tenths(took),
                            " (",
                            kui::tr(ui, "running", "进行中"),
                            ")",
                        ));
                    }
                    ux = kui_ui::clamp01(seg.start / dur);
                    r_i = row_idx;
                    show_done_chk = is_done_seg;
                }
            }
        },
        Handoff ho_t => {
            if ho_t.index >= 0 && ho_t.index < tm.handoffs.len {
                let ho .= tm.handoffs[ho_t.index];
                let r_from = find_participant_idx(tm.participants, ho.from);
                let r_to = find_participant_idx(tm.participants, ho.to);
                if r_from >= 0 && r_to >= 0 {
                    has_data = true;
                    head_buf.append(str(
                        participant_display_name(tm.participants[r_from], zh),
                        " → ",
                        participant_display_name(tm.participants[r_to], zh),
                    ));
                    badge_txt = kui::tr(ui, "Hand-off", "交接");
                    col = row_colors[r_from];
                    let lbl, ok = handoff_display_label(ho, zh);
                    if ok {
                        body_buf.append(lbl);
                    } else {
                        body_buf.append(kui::tr(ui, "Context hand-off", "上下文交接"));
                    }
                    meta_buf.append(str(kui::tr(ui, "Sent at", "发送于"), " ", format_secs_axis(ho.at)));
                    ux = kui_ui::clamp01(ho.at / dur);
                    r_i = min(r_from, r_to);
                    show_done_chk = true;
                }
            }
        },
        None => {},
    }

    if !has_data {
        return kui_ui::div(ui), false;
    }

    let align_right = ux > 0.58;
    let top_y = max(2.0, min(plot_h - 76.0, r_i * ROW_H + 4.0));
    let smooth_ux = kui::pro_spring_f32(ui, tip_ux_eid(base), kui_ui::clampf(ux, 0.02, 0.52), 0.20);
    let smooth_top = kui::pro_spring_f32(ui, tip_top_eid(base), top_y, 0.20);
    let pop_dy = 5.0 * (1.0 - pop_amt);

    let card_max_w = min(264.0, max(160.0, plot_w - 16.0));
    let card_min_w = min(184.0, card_max_w);

    var badge_el = kui_ui::div(ui)
        .h(18.0)
        .px_pad(6.0)
        .flex_none()
        .rounded(4.0)
        .bg(col.opacity(0.14))
        .flex_row()
        .items_center()
        .gap(4.0);
    if show_done_chk {
        badge_el = badge_el.child(kui::pro_check_draw(ui, tip_chk_eid(base), true, 12.0, false, col));
    }
    badge_el = badge_el.child(
        kui_ui::text_el(ui, badge_txt)
            .text_size(11.0)
            .font_medium()
            .text_color(col)
            .whitespace_nowrap(),
    );

    let pop_card = kui_ui::div(ui)
        .id_u64(tip_card_eid(base))
        .min_w(card_min_w)
        .max_w(card_max_w)
        .px_pad(11.0)
        .py_pad(9.0)
        .rounded(10.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line_strong)
        .shadow_md()
        .flex_col()
        .gap(3.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::text_el(ui, head_buf)
                        .min_w_0()
                        .truncate()
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.ink),
                )
                .child(badge_el),
        )
        .child(
            kui_ui::text_el(ui, body_buf)
                .text_size(12.0)
                .line_height(16.0)
                .text_color(p.text),
        )
        .child(
            kui_ui::text_el(ui, meta_buf)
                .text_size(11.5)
                .text_color(p.muted),
        );

    var wrap = kui_ui::div(ui)
        .overlay()
        .absolute()
        .top(smooth_top + pop_dy)
        .opacity(vis_alpha)
        .child(pop_card);

    if align_right {
        wrap = wrap.right(8.0);
    } else {
        let left_px = min(
            kui_ui::clampf(smooth_ux, 0.02, 0.52) * plot_w,
            max(4.0, plot_w - card_max_w - 8.0),
        );
        wrap = wrap.left(left_px);
    }

    return wrap, true;
}

fn build_x_axis(
    ui: kui_ui::Ui&,
    base: u64,
    now_s: f32,
    dur: f32,
    plot_w: f32,
    scrub_x: f32,
    scrub_alpha: f32,
    card_bg: kgpui::Hsla,
    blue_c: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let now_frac = kui_ui::clamp01(now_s / dur);
    var axis = kui_ui::div(ui).w_full().h(AXIS_H).relative();

    var step: i64 = 0;
    while step <= 4 {
        let frac: f32 = step / 4.0;
        // Hide static tick when the moving `now` pill sits right on top of it
        let collides_with_now = abs(frac - now_frac) < 0.065;
        if !collides_with_now {
            let tick_str = format_secs_axis(dur * frac);
            var tick_el = kui_ui::div(ui)
                .absolute()
                .top(6.0)
                .child(
                    kui_ui::text_el(ui, tick_str)
                        .text_size(11.0)
                        .line_height(16.0)
                        .text_color(p.faint)
                        .whitespace_nowrap(),
                );
            if step == 0 {
                tick_el = tick_el.left(0.0);
            } else if step == 4 {
                tick_el = tick_el.right(0.0);
            } else {
                tick_el = tick_el.left(max(0.0, frac * plot_w - 12.0));
            }
            axis = axis.child(tick_el);
        }
        step += 1;
    }

    let now_left = kui_ui::clampf(
        kui_ui::clampf(now_frac, 0.03, 0.94) * plot_w - 16.0,
        0.0,
        max(0.0, plot_w - 38.0),
    );
    axis = axis.child(
        kui_ui::div(ui)
            .id_u64(now_pill_eid(base))
            .absolute()
            .top(5.0)
            .left(now_left)
            .h(18.0)
            .px_pad(6.0)
            .rounded(5.0)
            .bg(blue_c.opacity(0.14))
            .flex_row()
            .items_center()
            .child(
                kui_ui::text_el(ui, format_secs_axis(now_s))
                    .text_size(11.0)
                    .font_medium()
                    .text_color(blue_c)
                    .whitespace_nowrap(),
            ),
    );

    if scrub_alpha > 0.01 {
        let scrub_left = kui_ui::clampf(
            kui_ui::clampf(scrub_x, 0.03, 0.94) * plot_w - 16.0,
            0.0,
            max(0.0, plot_w - 38.0),
        );
        axis = axis.child(
            kui_ui::div(ui)
                .id_u64(scrub_pill_eid(base))
                .absolute()
                .top(4.0)
                .left(scrub_left)
                .h(18.0)
                .px_pad(6.0)
                .rounded(5.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line_strong)
                .opacity(scrub_alpha)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, format_secs_axis(scrub_x * dur))
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        );
    }

    axis
}

// --- Main Render Entry Point (1:1 Rust Parity) ---

fn render(tm: AgentTiming&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let id_s = tm.id_str();
    let base = kui_ui::eid_hash(id_s);

    if !tm.has_started_at {
        tm.started_at = kui_ui::now_secs();
        tm.has_started_at = true;
    }

    let dur = max(1.0, tm.duration_secs);
    let pre_now_s = tm.current_now_secs(rm);

    // Handle clicks, replay, hover inspect, scrubber, and keyboard navigation BEFORE layout/paint
    handle_interactions(tm, ui, base, pre_now_s, rm);

    let now_s = tm.current_now_secs(rm);
    let wall_ms = max(0.0, (kui_ui::now_secs() - tm.started_at) as f32) * 1000.0;

    let any_open_at_now = has_any_open_segment(tm.segments, now_s);
    if ((tm.live || tm.replay_mode) && (any_open_at_now || now_s < dur - 0.02) && !rm)
        || (tm.loading && !rm)
    {
        ui.request_animation_frame();
    }
    if tm.replay_mode && now_s >= dur - 0.02 {
        tm.replay_mode = false;
        tm.base_now_secs = dur;
    }

    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { kui_ui::rgb(0xffffff) };
    let card_border = if p.dark {
        kui_ui::hsla(0.0, 0.0, 1.0, 0.09)
    } else {
        kui_ui::hsla(0.0, 0.0, 0.0, 0.065)
    };
    let amber_c = if p.dark { kui_ui::rgb(0xffb35c) } else { kui_ui::rgb(0xe08a00) };
    let blue_c = if p.dark { kui_ui::rgb(0x6cbcff) } else { kui_ui::rgba(0x0060e2c7) };
    let grid_c = if p.dark {
        kui_ui::hsla(0.0, 0.0, 1.0, 0.05)
    } else {
        kui_ui::hsla(0.0, 0.0, 0.0, 0.038)
    };
    let base_c = if p.dark {
        kui_ui::hsla(0.0, 0.0, 1.0, 0.12)
    } else {
        kui_ui::hsla(0.0, 0.0, 0.0, 0.10)
    };
    let scrub_line_c = p.ink.opacity(0.32);

    // Responsive card & plot width derived from measured layout or viewport (NEVER hardcoded 560px)
    let est_card_w = if ui.viewport_w > 40.0 { min(780.0, ui.viewport_w) } else { 780.0 };
    let narrow = est_card_w < 460.0;
    let gutter_w: f32 = if narrow { 104.0 } else { GUTTER_W };
    let card_inner_w = max(120.0, est_card_w - 36.0);

    let waiting_now = has_active_waiting_segment(tm.segments, now_s);
    let visible_handoffs_count = count_visible_handoffs(tm.handoffs, now_s);

    let title_txt: const u8[:] = if !tm.has_title || tm.title_buf.len == 0 {
        kui::tr(ui, "Agent timing", "智能体时序波形")
    } else if bytes_eq(tm.title_buf, "Fix the cart total") {
        kui::tr(ui, "Fix the cart total", "修复购物车总价计算")
    } else {
        tm.title_buf
    };

    let header = build_header(
        ui,
        base,
        id_s,
        title_txt,
        waiting_now,
        visible_handoffs_count,
        now_s,
        narrow,
        zh,
        amber_c,
        p,
    );

    if tm.loading {
        let ph_raw = wall_ms / 1100.0;
        let phase: f32 = if rm { 0.5 } else { ph_raw - floor(ph_raw) };
        let skel = build_loading_rows(ui, phase, card_inner_w);
        let card = kui_ui::div(ui)
            .id_u64(loading_eid(base))
            .w_full()
            .max_w(780.0)
            .min_w_0()
            .pt(14.0)
            .pr(18.0)
            .pb(10.0)
            .pl(16.0)
            .rounded(10.0)
            .bg(card_bg)
            .border_1()
            .border_color(card_border)
            .shadow(pro_card_shadow_token(p.dark))
            .flex_col()
            .child(header)
            .child(skel);
        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .flex_row()
            .justify_center()
            .child(card);
    }

    if tm.empty || tm.participants.len == 0 {
        let empty_el = kui::pro_empty_state(
            ui,
            kui::ProIcon.Activity,
            kui::tr(ui, "Nothing happened yet", "尚无时序信号"),
            kui::tr(
                ui,
                "Participant signal lines, tool calls, and hand-offs render along the time axis.",
                "参与者信号波形、工具调用高电平与跨行交接虚线将沿时间轴展开。",
            ),
        );
        let card = kui_ui::div(ui)
            .id_u64(empty_eid(base))
            .w_full()
            .max_w(780.0)
            .min_w_0()
            .pt(14.0)
            .pr(18.0)
            .pb(10.0)
            .pl(16.0)
            .rounded(10.0)
            .bg(card_bg)
            .border_1()
            .border_color(card_border)
            .shadow(pro_card_shadow_token(p.dark))
            .flex_col()
            .child(header)
            .child(empty_el);
        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .flex_row()
            .justify_center()
            .child(card);
    }

    let p_eid = plot_eid(base);
    let measured_pw = ui.bounds_of(p_eid).size.width;
    var plot_w = max(80.0, card_inner_w - gutter_w);
    if measured_pw > 20.0 {
        if abs(tm.measured_plot_w - measured_pw) > 0.5 {
            tm.measured_plot_w = measured_pw;
            ui.request_animation_frame();
        }
        plot_w = measured_pw;
    } else {
        tm.measured_plot_w = plot_w;
    }

    let row_colors = compute_row_colors(tm.participants, p);
    let row_alphas = compute_row_alphas(
        ui,
        base,
        tm.participants,
        tm.segments,
        tm.handoffs,
        tm.has_hovered_who,
        tm.hovered_who,
        tm.inspected,
    );
    let seg_alphas = compute_seg_alphas(
        ui,
        base,
        tm.segments,
        tm.has_hovered_who,
        tm.hovered_who,
        tm.inspected,
    );
    let ho_alphas = compute_ho_alphas(
        ui,
        base,
        tm.handoffs,
        tm.has_hovered_who,
        tm.hovered_who,
        tm.inspected,
    );

    let names_col = build_names_col(
        ui,
        base,
        tm.participants,
        tm.segments,
        row_colors,
        row_alphas,
        now_s,
        gutter_w,
        tm.live || tm.replay_mode,
        zh,
        amber_c,
        p,
    );

    let raw_scrub_x, scrub_moving = tm.scrubber_slide.value(rm);
    if scrub_moving { ui.request_animation_frame(); }
    let scrub_x = kui_ui::clamp01(raw_scrub_x);
    let scrub_alpha = kui_ui::clamp01(kui::pro_spring_f32(
        ui,
        scrub_alpha_eid(base),
        if tm.has_scrubber { 1.0 } else { 0.0 },
        0.18,
    ));

    let plot_h = tm.participants.len * ROW_H;
    let pulse_raw = wall_ms / 1800.0;
    let pulse_phase: f32 = if rm { 0.0 } else { pulse_raw - floor(pulse_raw) };

    let plot_canvas = build_plot_canvas(
        ui,
        plot_w,
        plot_h,
        tm.participants,
        tm.segments,
        tm.handoffs,
        row_colors,
        row_alphas,
        seg_alphas,
        ho_alphas,
        now_s,
        dur,
        pulse_phase,
        scrub_x,
        scrub_alpha,
        rm,
        card_bg,
        amber_c,
        blue_c,
        grid_c,
        base_c,
        scrub_line_c,
    );

    var plot_box = kui_ui::div(ui)
        .id_u64(p_eid)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(
            ui,
            "Timing diagram steps and hand-offs; use arrow keys to inspect",
            "智能体时序波形与交接信号；可使用方向键逐步检视",
        ))
        .tab_index(0)
        .w_full()
        .h(plot_h)
        .relative()
        .focus_ring(p.focus)
        .child(plot_canvas);

    plot_box = append_segment_hitboxes(
        plot_box,
        ui,
        base,
        tm.participants,
        tm.segments,
        row_colors,
        seg_alphas,
        now_s,
        dur,
        plot_w,
        zh,
        amber_c,
        p,
    );

    plot_box = append_handoff_hitboxes(
        plot_box,
        ui,
        base,
        tm.participants,
        tm.handoffs,
        now_s,
        dur,
        plot_w,
    );

    let pop_el, has_pop = build_inspection_popover(
        ui,
        base,
        tm,
        row_colors,
        now_s,
        dur,
        plot_w,
        plot_h,
        zh,
        card_bg,
        amber_c,
        p,
    );
    if has_pop {
        plot_box = plot_box.child(pop_el);
    }

    let x_axis = build_x_axis(
        ui,
        base,
        now_s,
        dur,
        plot_w,
        scrub_x,
        scrub_alpha,
        card_bg,
        blue_c,
        p,
    );

    let right_col = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_col()
        .child(plot_box)
        .child(x_axis);

    let card = kui_ui::div(ui)
        .id_u64(card_eid(base))
        .w_full()
        .max_w(780.0)
        .min_w_0()
        .pt(14.0)
        .pr(18.0)
        .pb(10.0)
        .pl(16.0)
        .rounded(10.0)
        .bg(card_bg)
        .border_1()
        .border_color(card_border)
        .shadow(pro_card_shadow_token(p.dark))
        .flex_col()
        .child(header)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_start()
                .child(names_col)
                .child(right_col),
        );

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .flex_row()
        .justify_center()
        .child(card)
}

// Backwards-compatible `(ui, tm)` overload matching legacy call order.
fn render(ui: kui_ui::Ui&, tm: AgentTiming&) -> kui_ui::El {
    render(tm, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: AgentTiming[16] = [AgentTiming {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("agent-timing"); }
    buf48(str("agent-timing-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let tm .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        tm = new(sid);
    }
    tm.render(ui)
}
