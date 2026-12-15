// RateLimitPlanner — 24-hour API TPM capacity scheduler with vertical gradient load curve,
// fine -45deg red PathBuilder overflow hatching above ceiling, interactive bar dragging with
// 10-minute snap, chart hover scrubbing + floating popover tooltip, lane hover spotlight,
// keyboard nudging/removal, "+ Add run", and one-click "Spread out" peak elimination.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, ARIA, and interaction pure-K port of upstream KUI:
//   - registry/src/components/rate_limit_planner.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs ("rate-limit-planner")

namespace kui_rate_limit_planner;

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
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.pro_icons;
import components.pro_chrome;

// --- Constants & Capacity Limits ---

const CARD_MAX_W: f32 = 760.0;
const WHO_COL_W: f32 = 206.0;
const CHART_H: f32 = 142.0;
const LANE_H: f32 = 34.0;
const SAMPLE_COUNT: i64 = 145; // Every 10 minutes across 1440m
const MAX_RUNS: i64 = 24;
const MAX_EVENTS: i64 = 16;

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:rate_limit_planner:slot0",  "demo:rate_limit_planner:slot1",
    "demo:rate_limit_planner:slot2",  "demo:rate_limit_planner:slot3",
    "demo:rate_limit_planner:slot4",  "demo:rate_limit_planner:slot5",
    "demo:rate_limit_planner:slot6",  "demo:rate_limit_planner:slot7",
    "demo:rate_limit_planner:slot8",  "demo:rate_limit_planner:slot9",
    "demo:rate_limit_planner:slot10", "demo:rate_limit_planner:slot11",
    "demo:rate_limit_planner:slot12", "demo:rate_limit_planner:slot13",
    "demo:rate_limit_planner:slot14", "demo:rate_limit_planner:slot15",
];

// --- ElementId Helpers (matching `pro_eid(&self.id, ...)` in rate_limit_planner.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn eid_pair(base: u64, prefix: const u8[:], key: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_child(base, prefix), key)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "rate-limit-planner" })
}

fn card_eid(base: u64) -> u64 { eid_key(base, "rlp-card") }
fn spread_eid(base: u64) -> u64 { eid_key(base, "spread-btn") }
fn add_run_eid(base: u64) -> u64 { eid_key(base, "add-run") }
fn load_runs_eid(base: u64) -> u64 { eid_key(base, "load-runs") }
fn runs_cnt_eid(base: u64) -> u64 { eid_key(base, "rlp-runs-cnt") }
fn tot_m_eid(base: u64) -> u64 { eid_key(base, "rlp-tot-m") }
fn ok_chk_eid(base: u64) -> u64 { eid_key(base, "rlp-ok-chk") }
fn health_lbl_eid(base: u64) -> u64 { eid_key(base, "rlp-health-lbl") }
fn peak_pct_eid(base: u64) -> u64 { eid_key(base, "rlp-peak-pct") }
fn scrub_alpha_eid(base: u64) -> u64 { eid_key(base, "rlp-scrub-a") }
fn sel_curve_eid(base: u64) -> u64 { eid_key(base, "rlp-sel-curve") }
fn hov_tip_eid(base: u64) -> u64 { eid_key(base, "rlp-hov-tip") }
fn chart_hit_eid(base: u64) -> u64 { eid_key(base, "chart-hit") }
fn lanes_eid(base: u64) -> u64 { eid_key(base, "lanes") }
fn any_spot_eid(base: u64) -> u64 { eid_key(base, "rlp-any-spot") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "rlp-toast") }
fn peak_callout_eid(base: u64) -> u64 { eid_key(base, "rlp-peak-callout") }

fn roff_eid(base: u64, run_id: const u8[:]) -> u64 { eid_pair(base, "roff", run_id) }
fn spot_eid(base: u64, run_id: const u8[:]) -> u64 { eid_pair(base, "rlp-spot", run_id) }
fn bw_eid(base: u64, run_id: const u8[:]) -> u64 { eid_pair(base, "rlp-bw", run_id) }
fn who_btn_eid(base: u64, run_id: const u8[:]) -> u64 { eid_pair(base, "who-btn", run_id) }
fn lane_eid(base: u64, run_id: const u8[:]) -> u64 { eid_pair(base, "lane", run_id) }
fn bar_eid(base: u64, run_id: const u8[:]) -> u64 { eid_pair(base, "bar", run_id) }
fn rm_eid(base: u64, run_id: const u8[:]) -> u64 { eid_pair(base, "rm", run_id) }

// --- UTF-8 Safe Bounded Buffers, Strings, Formatting & Math Helpers ---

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

fn bytes_eq(lhs: const u8[:], rhs: const u8[:]) -> bool {
    if lhs.len != rhs.len { return false; }
    var idx: i64 = 0;
    while idx < lhs.len {
        if lhs[idx] != rhs[idx] { return false; }
        idx += 1;
    }
    true
}

fn bytes_eq_ci(lhs: const u8[:], rhs: const u8[:]) -> bool {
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

fn contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 || needle.len > hay.len { return false; }
    var i: i64 = 0;
    let limit_i = hay.len - needle.len;
    while i <= limit_i {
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

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn rem_1440(m: i64) -> i64 {
    var r = m % 1440;
    if r < 0 { r += 1440; }
    r
}

fn rem_1440_f(m: f32) -> f32 {
    var r = m;
    while r < 0.0 { r += 1440.0; }
    while r >= 1440.0 { r -= 1440.0; }
    r
}

fn rem_24(h: i64) -> i64 {
    var r = h % 24;
    if r < 0 { r += 24; }
    r
}

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

fn point_in_bounds(b: kui_ui::Bounds, x: f32, y: f32) -> bool {
    b.size.width > 0.5
        && b.size.height > 0.5
        && x >= b.origin.x
        && x <= b.origin.x + b.size.width
        && y >= b.origin.y
        && y <= b.origin.y + b.size.height
}

fn rlp_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// Format minutes after midnight (`0..1440`) as `"HH:MM"` (1:1 Rust `format_clock_hhmm`).
fn format_clock_hhmm(min_of_day: i64) -> u8[..12] {
    let m = rem_1440(min_of_day);
    let hh = m / 60;
    let mm = m % 60;
    var out: u8[..12] = [];
    if hh < 10 { out.append("0"); }
    format(out, hh, ":");
    if mm < 10 { out.append("0"); }
    format(out, mm);
    out
}

fn format_k(tpm: f32) -> u8[..16] {
    var out: u8[..16] = [];
    if tpm >= 1000000.0 {
        let tenths = round((tpm as f64) / 100000.0) as i64;
        format(out, tenths / 10, ".", tenths % 10, "M");
        return out;
    }
    if tpm >= 1000.0 {
        let k = round((tpm as f64) / 1000.0) as i64;
        format(out, k, "k");
        return out;
    }
    let iv = round(tpm as f64) as i64;
    format(out, iv);
    out
}

fn run_color(slot: i64, p: kui::ProPalette) -> kgpui::Hsla {
    var m = slot % 6;
    if m < 0 { m += 6; }
    if m == 0 { return p.blue; }
    if m == 1 { return p.purple; }
    if m == 2 { return p.teal; }
    if m == 3 { return p.pink; }
    if m == 4 { return p.orange; }
    p.green
}

// --- Public Data Types & Builders (1:1 Rust Parity) ---

// Capacity health state relative to the API ceiling and safety buffer.
enum LimitHealth {
    Under,
    Close,
    Over,
}

// One scheduled agent batch job in `RateLimitPlanner`.
struct PlannedRun {
    id: u8[..48] = [],
    name: u8[..96] = [],
    has_name_zh: bool = false,
    name_zh: u8[..96] = [],
    start_min: i64 = 0,
    peak_tpm: f32 = 1000.0,
    rise_min: f32 = 45.0,
    half_life_min: f32 = 75.0,
    color_idx: i64 = 0,
    pinned_running: bool = false,
}

fn planned_run_new(id: const u8[:], name: const u8[:], start_min: i64, peak_tpm: f32) -> PlannedRun {
    PlannedRun {
        id: buf48(id),
        name: buf96(name),
        has_name_zh: false,
        name_zh: [],
        start_min: rem_1440(start_min),
        peak_tpm: max(1000.0, peak_tpm),
        rise_min: 45.0,
        half_life_min: 75.0,
        color_idx: 0,
        pinned_running: false,
    }
}

// Rust-style overloaded constructor `PlannedRun::new(id, name, start_min, peak_tpm)`.
fn new(id: const u8[:], name: const u8[:], start_min: i64, peak_tpm: f32) -> PlannedRun {
    planned_run_new(id, name, start_min, peak_tpm)
}

fn with_name_zh(run: PlannedRun, name_zh: const u8[:]) -> PlannedRun {
    var out = run;
    out.name_zh = buf96(name_zh);
    out.has_name_zh = name_zh.len > 0;
    out
}

fn with_rise_min(run: PlannedRun, rise_min: f32) -> PlannedRun {
    var out = run;
    out.rise_min = kui_ui::clampf(rise_min, 10.0, 240.0);
    out
}

fn with_half_life_min(run: PlannedRun, half_life_min: f32) -> PlannedRun {
    var out = run;
    out.half_life_min = kui_ui::clampf(half_life_min, 15.0, 300.0);
    out
}

fn with_color_idx(run: PlannedRun, color_idx: i64) -> PlannedRun {
    var out = run;
    out.color_idx = max(0, color_idx);
    out
}

fn with_pinned_running(run: PlannedRun, pinned_running: bool) -> PlannedRun {
    var out = run;
    out.pinned_running = pinned_running;
    out
}

fn display_name(run: PlannedRun, zh: bool) -> u8[..96] {
    if zh && run.has_name_zh && run.name_zh.len > 0 {
        return run.name_zh;
    }
    run.name
}

// Effective visual span of the run bar in minutes (`rise + 2.1 * half_life`, clamped `[60, 480]`).
fn visual_span_min(run: PlannedRun) -> f32 {
    kui_ui::clampf(run.rise_min + run.half_life_min * 2.1, 60.0, 480.0)
}

// Sample this run's token-per-minute contribution at `minute_of_day` (`0..1440`).
fn load_at_minute(run: PlannedRun, minute_of_day: f32) -> f32 {
    let sm: f32 = run.start_min;
    let dt = rem_1440_f(minute_of_day - sm);
    let cutoff = run.rise_min + run.half_life_min * 6.0;
    if dt > cutoff { return 0.0; }
    if dt <= run.rise_min {
        let u = kui_ui::clamp01(dt / max(1.0, run.rise_min));
        let sc = u * u * (3.0 - 2.0 * u);
        return run.peak_tpm * sc;
    }
    let hl = max(1.0, run.half_life_min);
    let decay = pow(0.5, ((dt - run.rise_min) / hl) as f64) as f32;
    run.peak_tpm * decay
}

fn run_avatar_seed(run: PlannedRun) -> u8[..128] {
    var out: u8[..128] = [];
    if contains_ci(run.id, "claude") || contains_ci(run.name, "claude")
        || contains_ci(run.id, "gpt") || contains_ci(run.name, "gpt")
        || contains_ci(run.id, "openai") || contains_ci(run.name, "openai")
        || contains_ci(run.id, "gemini") || contains_ci(run.name, "gemini")
        || contains_ci(run.id, "grok") || contains_ci(run.name, "grok")
    {
        let n1 = utf8_clip(run.id, 48);
        if n1 > 0 { out.append(run.id[0..n1]); }
        out.append(" ");
        let avail = 128 - out.len;
        let n2 = utf8_clip(run.name, avail);
        if n2 > 0 { out.append(run.name[0..n2]); }
        return out;
    }
    var brand: const u8[:] = "gemini";
    if bytes_eq_ci(run.id, "triage") {
        brand = "gemini";
    } else if bytes_eq_ci(run.id, "research") {
        brand = "claude";
    } else if bytes_eq_ci(run.id, "report") {
        brand = "gpt";
    } else if bytes_eq_ci(run.id, "review") {
        brand = "claude";
    } else {
        let bm = run.color_idx % 4;
        if bm == 0 { brand = "gemini"; }
        else if bm == 1 { brand = "claude"; }
        else if bm == 2 { brand = "gpt"; }
        else { brand = "grok"; }
    }
    out.append(brand);
    out.append(" ");
    let avail = 128 - out.len;
    let n2 = utf8_clip(run.name, avail);
    if n2 > 0 { out.append(run.name[0..n2]); }
    out
}

// Sampled 24-hour aggregate load curve and peak diagnostics.
struct LoadSummary {
    samples: f32[145] = [0.0; 145],
    peak_tpm: f32 = 0.0,
    peak_min: i64 = 0,
    total_tokens: i64 = 0,
    health: LimitHealth = LimitHealth.Under,
}

// Evaluate the 24-hour aggregate TPM curve and peak status for `runs` (1:1 Rust `compute_load_summary`).
fn compute_load_summary(
    runs: const PlannedRun[:],
    start_hour: i64,
    limit: f32,
    buffer: f32,
) -> LoadSummary {
    let base_min = rem_24(start_hour) * 60;
    var out = LoadSummary { peak_min: base_min, .. };
    var peak_tpm: f32 = 0.0;
    var peak_min: i64 = base_min;
    var total_tokens_f: f64 = 0.0;

    var si: i64 = 0;
    while si < SAMPLE_COUNT {
        let m = rem_1440(base_min + si * 10);
        let mf: f32 = m;
        var sum: f32 = 0.0;
        var ri: i64 = 0;
        while ri < runs.len {
            let v = load_at_minute(runs[ri], mf);
            if is_finite(v) && v > 0.0 {
                sum += v;
            }
            ri += 1;
        }
        if sum > peak_tpm {
            peak_tpm = sum;
            peak_min = m;
        }
        if si + 1 < SAMPLE_COUNT {
            total_tokens_f += (sum as f64) * 10.0;
        }
        out.samples[si] = sum;
        si += 1;
    }

    let safe_limit = max(1.0, limit);
    let safe_buf = kui_ui::clampf(buffer, 0.5, 0.99);
    let health = if peak_tpm > safe_limit {
        LimitHealth.Over
    } else if peak_tpm > safe_limit * safe_buf {
        LimitHealth.Close
    } else {
        LimitHealth.Under
    };

    out.peak_tpm = peak_tpm;
    out.peak_min = peak_min;
    out.total_tokens = max(0, round(total_tokens_f) as i64);
    out.health = health;
    out
}

fn load_default_overlapping_runs(dst: PlannedRun[..24]&) {
    dst.resize(4, PlannedRun {});
    dst[0] = planned_run_new("triage", "Inbox triage", 8 * 60, 46000.0)
        .with_name_zh("收件箱分流")
        .with_rise_min(45.0)
        .with_half_life_min(70.0)
        .with_color_idx(0)
        .with_pinned_running(true);
    dst[1] = planned_run_new("research", "Lead research", 11 * 60, 82000.0)
        .with_name_zh("潜客背景调研")
        .with_rise_min(55.0)
        .with_half_life_min(85.0)
        .with_color_idx(1);
    dst[2] = planned_run_new("report", "Report writer", 11 * 60 + 30, 74000.0)
        .with_name_zh("周报自动撰写")
        .with_rise_min(50.0)
        .with_half_life_min(90.0)
        .with_color_idx(2);
    dst[3] = planned_run_new("review", "Code review", 18 * 60 + 30, 36000.0)
        .with_name_zh("代码巡检")
        .with_rise_min(40.0)
        .with_half_life_min(65.0)
        .with_color_idx(3);
}

fn default_overlapping_runs() -> PlannedRun[..24] {
    var runs: PlannedRun[..24] = [];
    load_default_overlapping_runs(runs);
    runs
}

fn copy_runs_into(dst: PlannedRun[..24]&, src: const PlannedRun[:]) {
    let n = min(src.len, MAX_RUNS);
    dst.resize(n, PlannedRun {});
    var idx: i64 = 0;
    while idx < n {
        dst[idx] = src[idx];
        idx += 1;
    }
}

// Typed events emitted by `RateLimitPlanner` (1:1 Rust `RateLimitPlannerEvent`).
enum RateLimitPlannerEvent {
    RunsChanged { run_count: i64 },
    SelectedChanged { has_selected: bool, selected_id: u8[..48] },
    SpreadOut { run_count: i64, peak_pct: i64 },
}

// Interactive 24-hour API TPM capacity planner with red overflow hatching and draggable run bars.
struct RateLimitPlanner {
    id_str: u8[..48] = [],
    title: u8[..96] = [],
    title_zh: u8[..96] = [],
    runs: PlannedRun[..24] = [],
    limit_tpm: f32 = 120000.0,
    buffer: f32 = 0.80,
    start_hour: i64 = 6,
    has_selected: bool = false,
    selected_id: u8[..48] = [],
    has_hovered: bool = false,
    hovered_id: u8[..48] = [],
    has_last_active: bool = false,
    last_active_id: u8[..48] = [],
    has_hover_chart_frac: bool = false,
    hover_chart_frac: f32 = 0.0,
    scrub_slide: kui_ui::Slide = kui_ui::Slide {},
    drag_active: bool = false,
    drag_run_idx: i64 = -1,
    drag_origin_x: f32 = 0.0,
    drag_initial_offset_min: f32 = 0.0,
    toast_active: bool = false,
    toast_msg: u8[..128] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer { started: -100.0, paused: 0.0, hover_start: -1.0 },
    next_seq: i64 = 10,
    started_at_secs: f64 = -1.0,
    loading: bool = false,
    empty: bool = false,
    measured_card_w: f32 = CARD_MAX_W,
    measured_chart_w: f32 = 536.0,
    last_viewport_w: f32 = 0.0,
    event_log: RateLimitPlannerEvent[..16] = [],
}

fn push_event(m: RateLimitPlanner&, ev: RateLimitPlannerEvent) {
    if m.event_log.len >= MAX_EVENTS {
        var idx: i64 = 1;
        while idx < m.event_log.len {
            m.event_log[idx - 1] = m.event_log[idx];
            idx += 1;
        }
        m.event_log.resize(MAX_EVENTS - 1);
    }
    let pos = m.event_log.len;
    m.event_log.resize(pos + 1, ev);
}

fn planner_new(id: const u8[:]) -> RateLimitPlanner {
    var out = RateLimitPlanner {
        id_str: buf48(if id.len > 0 { id } else { "rate-limit-planner" }),
        title: buf96("Rate limit"),
        title_zh: buf96("速率限额规划"),
        limit_tpm: 120000.0,
        buffer: 0.80,
        start_hour: 6,
        scrub_slide: kui_ui::slide_snappy(0.5),
        next_seq: 10,
        started_at_secs: kui_ui::now_secs(),
        ..
    };
    load_default_overlapping_runs(out.runs);
    out
}

// Rust-style constructor `RateLimitPlanner::new(id)`.
fn new(id: const u8[:]) -> RateLimitPlanner {
    planner_new(id)
}

fn with_title(m: RateLimitPlanner, title: const u8[:]) -> RateLimitPlanner {
    var out = m;
    out.title = buf96(title);
    out
}

fn with_title_zh(m: RateLimitPlanner, title_zh: const u8[:]) -> RateLimitPlanner {
    var out = m;
    out.title_zh = buf96(title_zh);
    out
}

fn with_runs(m: RateLimitPlanner, runs: const PlannedRun[:]) -> RateLimitPlanner {
    var out = m;
    copy_runs_into(out.runs, runs);
    out
}

fn with_limit(m: RateLimitPlanner, limit: f32) -> RateLimitPlanner {
    var out = m;
    out.limit_tpm = max(1000.0, limit);
    out
}

fn with_buffer(m: RateLimitPlanner, buffer: f32) -> RateLimitPlanner {
    var out = m;
    out.buffer = kui_ui::clampf(buffer, 0.50, 0.98);
    out
}

fn with_start_hour(m: RateLimitPlanner, start_hour: i64) -> RateLimitPlanner {
    var out = m;
    out.start_hour = rem_24(start_hour);
    out
}

fn with_selected(m: RateLimitPlanner, selected: const u8[:]) -> RateLimitPlanner {
    var out = m;
    if selected.len > 0 {
        out.has_selected = true;
        out.selected_id = buf48(selected);
    } else {
        out.has_selected = false;
        out.selected_id.resize(0);
    }
    out
}

fn with_loading(m: RateLimitPlanner, loading: bool) -> RateLimitPlanner {
    var out = m;
    out.loading = loading;
    out
}

fn with_empty(m: RateLimitPlanner, empty: bool) -> RateLimitPlanner {
    var out = m;
    out.empty = empty;
    if empty {
        out.runs.resize(0);
    }
    out
}

fn runs(m: const RateLimitPlanner&) -> const PlannedRun[:] {
    m.runs
}

fn limit(m: const RateLimitPlanner&) -> f32 {
    m.limit_tpm
}

fn summary(m: const RateLimitPlanner&) -> LoadSummary {
    compute_load_summary(m.runs, m.start_hour, m.limit_tpm, m.buffer)
}

fn events(m: const RateLimitPlanner&) -> const RateLimitPlannerEvent[:] {
    m.event_log
}

fn drain_events(m: RateLimitPlanner&) -> RateLimitPlannerEvent[..16] {
    let n = m.event_log.len;
    var out: RateLimitPlannerEvent[..16] = [];
    out.resize(n, RateLimitPlannerEvent.RunsChanged { run_count: 0 });
    var idx: i64 = 0;
    while idx < n {
        out[idx] = m.event_log[idx];
        idx += 1;
    }
    m.event_log.resize(0);
    out
}

fn find_run_index(list: const PlannedRun[:], id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < list.len {
        if bytes_eq(list[idx].id, id) { return idx; }
        idx += 1;
    }
    -1
}

// Shift overlapping movable runs across the 24-hour window to minimize peak TPM below the ceiling.
fn spread_out(m: RateLimitPlanner&, zh: bool = false) {
    if m.runs.len < 2 {
        return;
    }
    let base_min = rem_24(m.start_hour) * 60;

    var placed: PlannedRun[..24] = [];
    var movable: PlannedRun[..24] = [];
    var idx: i64 = 0;
    while idx < m.runs.len {
        if m.runs[idx].pinned_running {
            let p_pos = placed.len;
            placed.resize(p_pos + 1, PlannedRun {});
            placed[p_pos] = m.runs[idx];
        } else {
            let m_pos = movable.len;
            movable.resize(m_pos + 1, PlannedRun {});
            movable[m_pos] = m.runs[idx];
        }
        idx += 1;
    }

    // Stable descending sort of movable runs by peak_tpm (matches Rust L478-482)
    var si: i64 = 1;
    while si < movable.len {
        let key_run = movable[si];
        var sj = si - 1;
        while sj >= 0 && movable[sj].peak_tpm < key_run.peak_tpm {
            movable[sj + 1] = movable[sj];
            sj -= 1;
        }
        movable[sj + 1] = key_run;
        si += 1;
    }

    var mi: i64 = 0;
    while mi < movable.len {
        let cand = movable[mi];
        let orig_off = rem_1440(cand.start_min - base_min);
        let max_off = max(60.0, 1440.0 - visual_span_min(cand)) as i64;
        var best_min = cand.start_min;
        var best_cost: f32 = 1.0e30;

        let p_slot = placed.len;
        placed.resize(p_slot + 1, cand);

        var off: i64 = 30;
        while off <= max_off {
            let try_min = rem_1440(base_min + off);
            placed[p_slot].start_min = try_min;
            let sim = compute_load_summary(placed, m.start_hour, m.limit_tpm, m.buffer);

            let d_off = abs(off - orig_off) as f32;
            let shift_pen = d_off * 4.5;
            let excess = sim.peak_tpm - m.limit_tpm * m.buffer;
            let over_pen: f32 = if excess > 0.0 { excess * 8.0 } else { 0.0 };
            let score = sim.peak_tpm + over_pen + shift_pen;
            if score < best_cost {
                best_cost = score;
                best_min = try_min;
            }
            off += 15;
        }
        placed[p_slot].start_min = best_min;
        mi += 1;
    }

    var ri: i64 = 0;
    while ri < m.runs.len {
        let pi = find_run_index(placed, m.runs[ri].id);
        if pi >= 0 {
            m.runs[ri].start_min = placed[pi].start_min;
        }
        ri += 1;
    }

    let after = summary(m);
    let pct = round(((after.peak_tpm / max(1.0, m.limit_tpm)) * 100.0) as f64) as i64;
    var msg: u8[..128] = [];
    if zh {
        format(msg, "已错峰排布 — 峰值降至限额的 ", pct, "%");
    } else {
        format(msg, "Spread runs — peak lowered to ", pct, "% of limit");
    }
    m.toast_active = true;
    m.toast_msg = msg;
    m.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };

    push_event(m, RateLimitPlannerEvent.SpreadOut { run_count: m.runs.len, peak_pct: pct });
    push_event(m, RateLimitPlannerEvent.RunsChanged { run_count: m.runs.len });
}

// Shift `id` earlier or later by `delta_min` minutes within the 24-hour window.
fn shift_run(m: RateLimitPlanner&, id: const u8[:], delta_min: i64) -> bool {
    let idx = find_run_index(m.runs, id);
    if idx < 0 { return false; }
    if m.runs[idx].pinned_running { return false; }
    let base_min = rem_24(m.start_hour) * 60;
    let max_off = max(30.0, 1440.0 - visual_span_min(m.runs[idx])) as i64;
    let cur_off = rem_1440(m.runs[idx].start_min - base_min);
    let next_off = max(0, min(max_off, cur_off + delta_min));
    m.runs[idx].start_min = rem_1440(base_min + next_off);
    push_event(m, RateLimitPlannerEvent.RunsChanged { run_count: m.runs.len });
    true
}

// Append a new agent job into the lowest-load time valley of the 24-hour day.
fn add_run(m: RateLimitPlanner&) {
    if m.runs.len >= MAX_RUNS { return; }
    m.next_seq += 1;
    let base_min = rem_24(m.start_hour) * 60;
    let cur = summary(m);
    var min_idx: i64 = 0;
    var min_val: f32 = 1.0e30;
    var si: i64 = 6;
    while si < 120 {
        let v = cur.samples[si];
        if v < min_val {
            min_val = v;
            min_idx = si;
        }
        si += 1;
    }
    let best_min = rem_1440(base_min + min_idx * 10);

    var en_name: const u8[:] = "Nightly evals";
    var zh_name: const u8[:] = "夜间评测跑批";
    var pk: f32 = 48000.0;
    let pick = m.next_seq % 3;
    if pick == 1 {
        en_name = "Docs sync";
        zh_name = "知识库增量同步";
        pk = 38000.0;
    } else if pick == 2 {
        en_name = "Churn signals";
        zh_name = "流失风险扫描";
        pk = 52000.0;
    }

    var rid: u8[..48] = [];
    format(rid, "run-", m.next_seq);
    let slot = m.runs.len % 6;
    let run = planned_run_new(rid, en_name, best_min, pk)
        .with_name_zh(zh_name)
        .with_color_idx(slot);

    m.empty = false;
    m.has_selected = true;
    m.selected_id = run.id;
    let pos = m.runs.len;
    m.runs.resize(pos + 1, run);
    push_event(m, RateLimitPlannerEvent.RunsChanged { run_count: m.runs.len });
}

// Remove `id` from the schedule.
fn remove_run(m: RateLimitPlanner&, id: const u8[:]) -> bool {
    let before = m.runs.len;
    var write_i: i64 = 0;
    var read_i: i64 = 0;
    while read_i < before {
        if !bytes_eq(m.runs[read_i].id, id) {
            if write_i != read_i {
                m.runs[write_i] = m.runs[read_i];
            }
            write_i += 1;
        }
        read_i += 1;
    }
    if write_i == before { return false; }
    m.runs.resize(write_i);
    if m.has_selected && bytes_eq(m.selected_id, id) {
        m.has_selected = false;
        m.selected_id.resize(0);
    }
    if m.has_hovered && bytes_eq(m.hovered_id, id) {
        m.has_hovered = false;
        m.hovered_id.resize(0);
    }
    if m.drag_active {
        m.drag_active = false;
        m.drag_run_idx = -1;
    }
    push_event(m, RateLimitPlannerEvent.RunsChanged { run_count: m.runs.len });
    true
}

// --- Vector & Canvas Drawing Helpers ---

fn spread_wave_icon(ui: kui_ui::Ui&, side: f32, color: kgpui::Hsla) -> kui_ui::El {
    let sc = side / 16.0;
    let sw = kui_ui::clampf(1.35 * sc, 1.05, 1.6);
    var dl = kui_ui::DrawList { .. };
    var wv = kui_ui::PathBuilder { .. };
    wv.move_to(kui_ui::point(2.4 * sc, 11.2 * sc));
    wv.quad_to(kui_ui::point(4.3 * sc, 11.2 * sc), kui_ui::point(6.0 * sc, 5.4 * sc));
    wv.quad_to(kui_ui::point(7.8 * sc, 5.4 * sc), kui_ui::point(9.5 * sc, 11.2 * sc));
    wv.quad_to(kui_ui::point(11.3 * sc, 11.2 * sc), kui_ui::point(13.2 * sc, 5.4 * sc));
    wv.stroke_into(dl, sw, color, false);

    var bs = kui_ui::PathBuilder { .. };
    bs.move_to(kui_ui::point(2.4 * sc, 13.5 * sc));
    bs.line_to(kui_ui::point(13.6 * sc, 13.5 * sc));
    bs.stroke_into(dl, sw, color, false);

    kui_ui::canvas_el(ui, side, side, dl.vertices).flex_none()
}

fn interp_samples(samples: const f32[:], frac_in: f32) -> f32 {
    if samples.len == 0 { return 0.0; }
    let last_i = samples.len - 1;
    let u = kui_ui::clamp01(frac_in) * last_i;
    var i0 = floor(u as f64) as i64;
    if i0 < 0 { i0 = 0; }
    if i0 > last_i { i0 = last_i; }
    let i1 = if i0 < last_i { i0 + 1 } else { last_i };
    let f = u - i0;
    samples[i0] + (samples[i1] - samples[i0]) * f
}

fn emit_vertical_gradient_area(
    dl: kui_ui::DrawList&,
    samples: const f32[:],
    chart_w: f32,
    chart_h: f32,
    pad_top: f32,
    plot_h: f32,
    y_max: f32,
    color: kgpui::Hsla,
    top_alpha: f32,
) {
    if samples.len < 2 || top_alpha <= 0.001 || chart_w <= 2.0 { return; }
    let last_f = (samples.len - 1) as f32;
    var min_y: f32 = chart_h;
    var k: i64 = 0;
    while k < samples.len {
        let norm = kui_ui::clamp01(samples[k] / y_max);
        let yv = pad_top + (1.0 - norm) * plot_h;
        if yv < min_y { min_y = yv; }
        k += 1;
    }
    let span_y = max(1.0, chart_h - min_y);
    let rg = kgpui::color_channels(color);
    let start_v = dl.begin_tris();
    k = 0;
    while k + 1 < samples.len {
        let x0 = (k / last_f) * chart_w;
        let x1 = ((k + 1) / last_f) * chart_w;
        let y0 = pad_top + (1.0 - kui_ui::clamp01(samples[k] / y_max)) * plot_h;
        let y1 = pad_top + (1.0 - kui_ui::clamp01(samples[k + 1] / y_max)) * plot_h;
        let a0 = top_alpha * kui_ui::clamp01((chart_h - y0) / span_y);
        let a1 = top_alpha * kui_ui::clamp01((chart_h - y1) / span_y);

        // Two Gouraud triangles reproduce vertical linear_gradient(180deg, top_alpha -> 0.0)
        dl.vertices.push(kui_ui::PathVertex { x: x0, y: y0,      r: rg.r, g: rg.g, b: rg.b, a: a0 });
        dl.vertices.push(kui_ui::PathVertex { x: x1, y: y1,      r: rg.r, g: rg.g, b: rg.b, a: a1 });
        dl.vertices.push(kui_ui::PathVertex { x: x1, y: chart_h, r: rg.r, g: rg.g, b: rg.b, a: 0.0 });

        dl.vertices.push(kui_ui::PathVertex { x: x0, y: y0,      r: rg.r, g: rg.g, b: rg.b, a: a0 });
        dl.vertices.push(kui_ui::PathVertex { x: x1, y: chart_h, r: rg.r, g: rg.g, b: rg.b, a: 0.0 });
        dl.vertices.push(kui_ui::PathVertex { x: x0, y: chart_h, r: rg.r, g: rg.g, b: rg.b, a: 0.0 });
        k += 1;
    }
    dl.end_tris(start_v);
}

fn build_chart_canvas(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    samples: const f32[:],
    has_sel_curve: bool,
    sel_color: kgpui::Hsla,
    sel_samples: const f32[:],
    sel_curve_alpha: f32,
    chart_w: f32,
    limit_val: f32,
    buffer_val: f32,
    y_max: f32,
    scrub_x: f32,
    scrub_alpha: f32,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    if chart_w <= 8.0 || samples.len < 2 {
        return kui_ui::canvas_el(ui, max(1.0, chart_w), CHART_H, dl.vertices);
    }

    let pad_top: f32 = 6.0;
    let plot_h = max(8.0, CHART_H - pad_top);
    let last_f = (samples.len - 1) as f32;
    let y_lim = pad_top + (1.0 - kui_ui::clamp01(limit_val / y_max)) * plot_h;
    let y_buf = pad_top + (1.0 - kui_ui::clamp01((limit_val * buffer_val) / y_max)) * plot_h;

    // 1. Vertical 3-hour guide lines (0..=8)
    var stp: i64 = 0;
    while stp <= 8 {
        let gx = (stp / 8.0) * chart_w;
        var vl = kui_ui::PathBuilder { .. };
        vl.move_to(kui_ui::point(gx, 0.0));
        vl.line_to(kui_ui::point(gx, CHART_H));
        vl.stroke_into(dl, 1.0, p.line_soft, false);
        stp += 1;
    }

    // 2. Buffer dashed line (80% of limit by default)
    var bx: f32 = 0.0;
    while bx < chart_w {
        let ex = min(bx + 2.5, chart_w);
        var seg = kui_ui::PathBuilder { .. };
        seg.move_to(kui_ui::point(bx, y_buf));
        seg.line_to(kui_ui::point(ex, y_buf));
        seg.stroke_into(dl, 1.0, p.line_strong.opacity(0.6), false);
        bx += 6.0;
    }

    // 3. Soft vertical linear gradient fill under aggregate curve (`0.16/0.11 -> 0.0`)
    emit_vertical_gradient_area(
        dl,
        samples,
        chart_w,
        CHART_H,
        pad_top,
        plot_h,
        y_max,
        p.blue,
        if p.dark { 0.16 } else { 0.11 },
    );

    // 4. Red tint + crisp fine -45deg PathBuilder diagonal hatch lines wherever curve > limit
    var has_overflow = false;
    var oi: i64 = 0;
    while oi < samples.len {
        if samples[oi] > limit_val + 10.0 {
            has_overflow = true;
            break;
        }
        oi += 1;
    }
    if has_overflow {
        var over_fill = kui_ui::PathBuilder { .. };
        over_fill.move_to(kui_ui::point(0.0, y_lim));
        var fi: i64 = 0;
        while fi < samples.len {
            let x = (fi / last_f) * chart_w;
            let v = max(samples[fi], limit_val);
            let y = pad_top + (1.0 - kui_ui::clamp01(v / y_max)) * plot_h;
            over_fill.line_to(kui_ui::point(x, y));
            fi += 1;
        }
        over_fill.line_to(kui_ui::point(chart_w, y_lim));
        over_fill.close();
        over_fill.fill_into(dl, p.red.opacity(if p.dark { 0.13 } else { 0.09 }));

        let hatch_c = p.red.opacity(if p.dark { 0.56 } else { 0.44 });
        let spacing: f32 = 5.5;
        var c_off: f32 = -CHART_H;
        while c_off <= chart_w + CHART_H {
            var active_seg = false;
            var st_x: f32 = 0.0;
            var st_y: f32 = 0.0;
            var en_x: f32 = 0.0;
            var en_y: f32 = 0.0;
            var sx: f32 = 0.0;
            while sx <= chart_w {
                let sy = sx - c_off;
                if sy >= 0.0 && sy <= y_lim {
                    let iv = interp_samples(samples, sx / chart_w);
                    let cy = pad_top + (1.0 - kui_ui::clamp01(iv / y_max)) * plot_h;
                    if sy >= cy && sy <= y_lim {
                        if !active_seg {
                            active_seg = true;
                            st_x = sx;
                            st_y = sy;
                        }
                        en_x = sx;
                        en_y = sy;
                    } else if active_seg {
                        let ddx = en_x - st_x;
                        let ddy = en_y - st_y;
                        if sqrt((ddx * ddx + ddy * ddy) as f64) > 1.2 {
                            var hl = kui_ui::PathBuilder { .. };
                            hl.move_to(kui_ui::point(st_x, st_y));
                            hl.line_to(kui_ui::point(en_x, en_y));
                            hl.stroke_into(dl, 1.2, hatch_c, false);
                        }
                        active_seg = false;
                    }
                } else if active_seg {
                    let ddx = en_x - st_x;
                    let ddy = en_y - st_y;
                    if sqrt((ddx * ddx + ddy * ddy) as f64) > 1.2 {
                        var hl = kui_ui::PathBuilder { .. };
                        hl.move_to(kui_ui::point(st_x, st_y));
                        hl.line_to(kui_ui::point(en_x, en_y));
                        hl.stroke_into(dl, 1.2, hatch_c, false);
                    }
                    active_seg = false;
                }
                sx += 1.5;
            }
            if active_seg {
                let ddx = en_x - st_x;
                let ddy = en_y - st_y;
                if sqrt((ddx * ddx + ddy * ddy) as f64) > 1.2 {
                    var hl = kui_ui::PathBuilder { .. };
                    hl.move_to(kui_ui::point(st_x, st_y));
                    hl.line_to(kui_ui::point(en_x, en_y));
                    hl.stroke_into(dl, 1.2, hatch_c, false);
                }
            }
            c_off += spacing;
        }
    }

    // 5. Dashed API limit ceiling line
    let ceil_c = if has_overflow { p.red.opacity(0.88) } else { p.line_strong };
    var lx: f32 = 0.0;
    while lx < chart_w {
        let ex = min(lx + 4.5, chart_w);
        var seg = kui_ui::PathBuilder { .. };
        seg.move_to(kui_ui::point(lx, y_lim));
        seg.line_to(kui_ui::point(ex, y_lim));
        seg.stroke_into(dl, 1.25, ceil_c, false);
        lx += 8.0;
    }

    // 6. Selected / hovered single-run curve overlay
    if has_sel_curve && sel_curve_alpha > 0.01 && sel_samples.len == samples.len {
        var sl = kui_ui::PathBuilder { .. };
        var si: i64 = 0;
        while si < sel_samples.len {
            let x = (si / last_f) * chart_w;
            let y = pad_top + (1.0 - kui_ui::clamp01(sel_samples[si] / y_max)) * plot_h;
            if si == 0 {
                sl.move_to(kui_ui::point(x, y));
            } else {
                sl.line_to(kui_ui::point(x, y));
            }
            si += 1;
        }
        sl.stroke_into(dl, 1.65, sel_color.opacity(sel_curve_alpha), false);
    }

    // 7. Aggregate curve stroke (ink below ceiling, red above ceiling)
    let base_stroke = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.78)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.76)
    };
    var ci: i64 = 0;
    while ci + 1 < samples.len {
        let v0 = samples[ci];
        let v1 = samples[ci + 1];
        let over = v0 > limit_val || v1 > limit_val;
        let x0 = (ci / last_f) * chart_w;
        let x1 = ((ci + 1) / last_f) * chart_w;
        let y0 = pad_top + (1.0 - kui_ui::clamp01(v0 / y_max)) * plot_h;
        let y1 = pad_top + (1.0 - kui_ui::clamp01(v1 / y_max)) * plot_h;
        var seg = kui_ui::PathBuilder { .. };
        seg.move_to(kui_ui::point(x0, y0));
        seg.line_to(kui_ui::point(x1, y1));
        seg.stroke_into(dl, if over { 2.0 } else { 1.65 }, if over { p.red } else { base_stroke }, false);
        ci += 1;
    }

    // 8. Peak dot marker
    var pk_idx: i64 = 0;
    var pk_val: f32 = samples[0];
    var pi: i64 = 1;
    while pi < samples.len {
        if samples[pi] > pk_val {
            pk_val = samples[pi];
            pk_idx = pi;
        }
        pi += 1;
    }
    let pk_x = (pk_idx / last_f) * chart_w;
    let pk_y = pad_top + (1.0 - kui_ui::clamp01(pk_val / y_max)) * plot_h;
    var pk_dot = kui_ui::PathBuilder { .. };
    pk_dot.add_circle(pk_x, pk_y, 3.5, 16);
    pk_dot.fill_into(dl, if pk_val > limit_val { p.red } else { p.blue });

    // 9. Smooth Slide::snappy hover crosshair
    if scrub_alpha > 0.01 {
        let hx = kui_ui::clamp01(scrub_x) * chart_w;
        let hv = interp_samples(samples, scrub_x);
        let hy = pad_top + (1.0 - kui_ui::clamp01(hv / y_max)) * plot_h;
        var ch = kui_ui::PathBuilder { .. };
        ch.move_to(kui_ui::point(hx, 0.0));
        ch.line_to(kui_ui::point(hx, CHART_H));
        ch.stroke_into(dl, 1.1, p.line_strong.opacity(scrub_alpha), false);

        var hd = kui_ui::PathBuilder { .. };
        hd.add_circle(hx, hy, 3.0, 14);
        hd.fill_into(dl, p.ink.opacity(scrub_alpha));
    }

    kui_ui::canvas_el(ui, chart_w, CHART_H, dl.vertices)
}

// --- Rolling Number, Tactile Control & Icon Button Helpers ---

fn rlp_rolling_int_el(
    ui: kui_ui::Ui&,
    eid: u64,
    value: f64,
    prefix: const u8[:],
    suffix: const u8[:],
    size_px: f32,
    medium: bool,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let rounded = round(shown) as i64;
    var buf: u8[..48] = [];
    if prefix.len > 0 { buf.append(prefix); }
    format(buf, rounded);
    if suffix.len > 0 { buf.append(suffix); }
    var el = kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .text_color(color)
        .whitespace_nowrap();
    if medium { el = el.font_medium(); }
    el
}

fn rlp_tactile(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    radius: f32,
    rest_bg: kgpui::Hsla,
    hover_bg: kgpui::Hsla,
    rest_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    selected: bool,
    full_width: bool,
    content: kui_ui::El,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let sel_t = kui::pro_spring_f32(ui, eid_key(eid, "sel"), if selected { 1.0 } else { 0.0 }, 0.20);
    let bg_mix = max(hov, sel_t * 0.65);
    let bdr_mix = max(hov, sel_t);
    let face_bg = kui::pro_mix_color(rest_bg, hover_bg, bg_mix);
    let face_bdr = kui::pro_mix_color(rest_border, hover_border, bdr_mix);
    let ix: f32 = if rm { 0.0 } else { min(1.8, 1.0 * down) };
    let iy: f32 = if rm { 0.0 } else { min(1.3, 0.8 * down) };

    var wrap = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .selected(selected)
        .tab_index(0)
        .relative()
        .rounded(radius)
        .cursor_pointer()
        .focus_ring(p.focus);
    if full_width {
        wrap = wrap.w_full();
    } else {
        wrap = wrap.flex_none();
    }

    if face_bg.a > 0.001 || face_bdr.a > 0.001 {
        var face = kui_ui::div(ui)
            .absolute()
            .top(iy)
            .left(ix)
            .right(ix)
            .bottom(iy)
            .rounded(max(2.0, radius - iy * 0.35))
            .bg(face_bg);
        if face_bdr.a > 0.001 {
            face = face.border_1().border_color(face_bdr);
        }
        wrap = wrap.child(face);
    }

    var body = kui_ui::div(ui)
        .relative()
        .top(if rm { 0.0 } else { 0.5 * down })
        .child(content);
    if full_width {
        body = body.w_full();
    }
    wrap.child(body)
}

fn rlp_icon_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    icon: kui::ProIcon,
    side: f32,
    active: bool,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let act = kui::pro_spring_f32(ui, eid_key(eid, "act"), if active { 1.0 } else { 0.0 }, 0.18);
    let base_bg = kui::pro_mix_color(kgpui::transparent_black(), p.chip, act);
    let face_bg = kui::pro_mix_color(base_bg, p.hover, hov * (1.0 - 0.35 * act));
    let fg = kui::pro_mix_color(kui::pro_mix_color(p.muted, p.ink, act), p.ink, hov * 0.75);
    let icon_px = kui_ui::clampf(round((side * 0.56) as f64) as f32, 12.0, 16.0)
        * (1.0 - (if rm { 0.0 } else { 0.10 * down }));
    let inset: f32 = if rm { 0.0 } else { 1.3 * down };

    var wrap = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .size(side)
        .flex_none()
        .relative()
        .rounded(7.0)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus);

    if face_bg.a > 0.001 {
        wrap = wrap.child(
            kui_ui::div(ui)
                .absolute()
                .top(inset)
                .left(inset)
                .right(inset)
                .bottom(inset)
                .rounded(max(2.0, min(7.0, (side - 2.0 * inset) * 0.5)))
                .bg(face_bg),
        );
    }

    wrap.child(kui_ui::div(ui).relative().child(kui::pro_icon(ui, icon, icon_px, fg)))
}

// --- Sub-Builders (`libtcc -O2` safe: dynamic slices + `while`) ---

fn build_loading_view(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    eid_card: u64,
    card_bg: kgpui::Hsla,
    card_border: kgpui::Hsla,
    card_w: f32,
    phase: f32,
) -> kui_ui::El {
    let skel_w = max(80.0, card_w - 34.0);
    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .py_pad(14.0)
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .id_u64(eid_card)
                .w_full()
                .max_w(CARD_MAX_W)
                .p(16.0)
                .rounded(12.0)
                .bg(card_bg)
                .border_1()
                .border_color(card_border)
                .shadow(rlp_card_shadow(p.dark))
                .flex_col()
                .gap(14.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, min(220.0, skel_w), 18.0, 5.0, phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, skel_w, CHART_H, 8.0, phase + 0.1))
                .child(kui::pro_skeleton_bar_shimmer(ui, skel_w, 30.0, 6.0, phase + 0.2))
                .child(kui::pro_skeleton_bar_shimmer(ui, skel_w, 30.0, 6.0, phase + 0.3)),
        )
}

fn build_empty_view(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    eid_card: u64,
    card_bg: kgpui::Hsla,
    card_border: kgpui::Hsla,
    rm: bool,
) -> kui_ui::El {
    let cta_label = kui::tr(ui, "Load 4-agent schedule", "加载 4 任务排程");
    let cta_btn = rlp_tactile(
        ui,
        load_runs_eid(base),
        cta_label,
        7.0,
        p.card,
        p.chip_hover,
        p.line_strong,
        p.line_strong,
        false,
        false,
        kui_ui::div(ui)
            .h(28.0)
            .px_pad(9.0)
            .flex_row()
            .items_center()
            .justify_center()
            .child(
                kui_ui::text_el(ui, cta_label)
                    .text_size(12.5)
                    .font_medium()
                    .text_color(p.ink)
                    .whitespace_nowrap(),
            ),
        p,
        rm,
    );

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .py_pad(14.0)
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .id_u64(eid_card)
                .w_full()
                .max_w(CARD_MAX_W)
                .rounded(12.0)
                .bg(card_bg)
                .border_1()
                .border_color(card_border)
                .shadow(rlp_card_shadow(p.dark))
                .child(
                    kui_ui::div(ui)
                        .w_full()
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
                                .child(kui::pro_icon(ui, kui::ProIcon.UsageChart, 18.0, p.muted)),
                        )
                        .child(
                            kui_ui::text_el(ui, kui::tr(ui, "No scheduled agent runs", "暂无计划运行任务"))
                                .text_size(14.0)
                                .font_medium()
                                .text_color(p.ink)
                                .text_center(),
                        )
                        .child(
                            kui_ui::div(ui)
                                .w_full()
                                .max_w(320.0)
                                .child(
                                    kui_ui::text_el(
                                        ui,
                                        kui::tr(
                                            ui,
                                            "Add recurring batch jobs to model aggregate TPM load against your API limit.",
                                            "添加智能体定时任务，预测全天聚合每分钟 Token 峰值并自动规避 429 限流。",
                                        ),
                                    )
                                        .text_size(13.0)
                                        .line_height(19.0)
                                        .text_color(p.muted)
                                        .text_center(),
                                ),
                        )
                        .child(kui_ui::div(ui).pt(4.0).child(cta_btn)),
                ),
        )
}

fn build_header(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    title_str: const u8[:],
    run_count: i64,
    total_m: f64,
    limit_tpm: f32,
    health: LimitHealth,
    peak_pct: i64,
    card_bg: kgpui::Hsla,
    rm: bool,
) -> kui_ui::El {
    let badge_bg = match health {
        Under => p.green_soft,
        Close => p.amber_soft,
        Over => p.red_soft,
    };
    let badge_fg = match health {
        Under => p.green_ink,
        Close => p.amber_ink,
        Over => p.red_ink,
    };
    let badge_status: const u8[:] = match health {
        Under => kui::tr(ui, "Under limit", "低于限额"),
        Close => kui::tr(ui, "Close to limit", "接近限额"),
        Over => kui::tr(ui, "Over limit", "超出限额"),
    };

    var lim_buf: u8[..32] = [];
    format(lim_buf, format_k(limit_tpm), " / ", kui::tr(ui, "min", "分钟"));

    var status_pill = kui_ui::div(ui)
        .h(22.0)
        .px_pad(8.0)
        .rounded(7.0)
        .bg(badge_bg)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(5.0);
    if health == LimitHealth.Under {
        status_pill = status_pill.child(kui::pro_check_draw(ui, ok_chk_eid(base), true, 12.5, false, p.green));
    } else {
        let _ = kui::pro_phase(ui, ok_chk_eid(base), false, 0.25, 0.25);
    }
    status_pill = status_pill
        .child(kui::pro_swap_label(ui, health_lbl_eid(base), badge_status, 12.0, badge_fg, true))
        .child(kui_ui::text_el(ui, "·").text_size(12.0).font_medium().text_color(badge_fg).whitespace_nowrap())
        .child(rlp_rolling_int_el(
            ui,
            peak_pct_eid(base),
            peak_pct,
            kui::tr(ui, "peak ", "峰值 "),
            "%",
            12.0,
            true,
            badge_fg,
        ));

    let spread_btn = rlp_tactile(
        ui,
        spread_eid(base),
        kui::tr(ui, "Spread out overlapping runs", "一键错峰排布重叠任务"),
        7.0,
        card_bg,
        p.chip_hover,
        p.line_strong,
        p.line_strong,
        false,
        false,
        kui_ui::div(ui)
            .h(28.0)
            .pl(8.0)
            .pr(10.0)
            .flex_row()
            .items_center()
            .gap(6.0)
            .child(spread_wave_icon(ui, 15.0, p.muted))
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "Spread out", "一键错峰"))
                    .text_size(12.5)
                    .font_medium()
                    .text_color(p.ink)
                    .whitespace_nowrap(),
            ),
        p,
        rm,
    );

    kui_ui::div(ui)
        .w_full()
        .px_pad(16.0)
        .pt(16.0)
        .flex_row()
        .flex_wrap()
        .items_start()
        .justify_between()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .flex_col()
                .gap(2.0)
                .child(
                    kui_ui::text_el(ui, title_str)
                        .text_size(15.0)
                        .line_height(22.0)
                        .font_medium()
                        .text_color(p.strong)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .flex_wrap()
                        .items_center()
                        .gap(5.0)
                        .child(rlp_rolling_int_el(
                            ui,
                            runs_cnt_eid(base),
                            run_count,
                            "",
                            kui::tr(ui, " runs", " 个任务"),
                            12.0,
                            false,
                            p.muted,
                        ))
                        .child(kui_ui::text_el(ui, "·").text_size(12.0).text_color(p.muted).whitespace_nowrap())
                        .child(rlp_rolling_int_el(
                            ui,
                            tot_m_eid(base),
                            max(1.0, total_m),
                            "",
                            kui::tr(ui, "M tokens", "M Tokens"),
                            12.0,
                            false,
                            p.muted,
                        ))
                        .child(kui_ui::text_el(ui, "·").text_size(12.0).text_color(p.muted).whitespace_nowrap())
                        .child(kui_ui::text_el(ui, lim_buf).text_size(12.0).text_color(p.muted).whitespace_nowrap()),
                ),
        )
        .child(
            kui_ui::div(ui)
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(8.0)
                .child(status_pill)
                .child(spread_btn),
        )
}

fn build_chart_row(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    summary_samples: const f32[:],
    peak_tpm: f32,
    peak_min: i64,
    health: LimitHealth,
    has_sel_curve: bool,
    sel_color: kgpui::Hsla,
    sel_samples: const f32[:],
    sel_curve_alpha: f32,
    base_min: i64,
    limit_tpm: f32,
    buffer: f32,
    y_max: f32,
    who_col_w: f32,
    right_pad: f32,
    chart_w: f32,
    hover_chart_active: bool,
    scrub_x: f32,
    scrub_alpha: f32,
    tip_amt: f32,
    card_bg: kgpui::Hsla,
) -> kui_ui::El {
    let limit_y_frac = 1.0 - kui_ui::clampf(limit_tpm / y_max, 0.05, 0.95);
    let buf_y_frac = 1.0 - kui_ui::clampf((limit_tpm * buffer) / y_max, 0.05, 0.95);
    let lim_top = kui_ui::clampf(limit_y_frac * (CHART_H - 6.0), 2.0, CHART_H - 18.0);
    let buf_top = kui_ui::clampf(buf_y_frac * (CHART_H - 6.0), 22.0, CHART_H - 28.0);

    let chart_canvas = build_chart_canvas(
        ui,
        p,
        summary_samples,
        has_sel_curve,
        sel_color,
        sel_samples,
        sel_curve_alpha,
        chart_w,
        limit_tpm,
        buffer,
        y_max,
        scrub_x,
        scrub_alpha,
    );

    var chart_hit = kui_ui::div(ui)
        .id_u64(chart_hit_eid(base))
        .relative()
        .flex_1()
        .min_w_0()
        .h_full()
        .border_b_1()
        .border_color(p.line_strong)
        .child(chart_canvas);

    // Peak callout hides whenever hovering/scrubbing the chart (1:1 Rust L1197)
    if !hover_chart_active {
        var peak_lbl: u8[..48] = [];
        format(
            peak_lbl,
            kui::tr(ui, "Peak", "峰值"),
            " ",
            format_k(peak_tpm),
            " · ",
            format_clock_hhmm(peak_min),
        );
        let peak_x_frac = kui_ui::clampf(rem_1440(peak_min - base_min) / 1440.0, 0.08, 0.78);
        let est_pill_w = max(84.0, (peak_lbl.len as f32) * 6.0 + 16.0);
        let call_x = kui_ui::clampf(peak_x_frac * chart_w - 42.0, 2.0, max(2.0, chart_w - est_pill_w - 2.0));
        let call_y = kui_ui::clampf(
            6.0 + (1.0 - kui_ui::clamp01(peak_tpm / y_max)) * (CHART_H - 6.0) - 25.0,
            0.0,
            CHART_H - 26.0,
        );
        let peak_pill_bg = if health == LimitHealth.Over {
            p.red_soft
        } else if p.dark {
            p.logo_tile
        } else {
            card_bg
        };
        let peak_pill_fg = if health == LimitHealth.Over { p.red_ink } else { p.ink };
        let peak_pill_bdr = if health == LimitHealth.Over { p.red.opacity(0.32) } else { p.line_strong };

        chart_hit = chart_hit.child(
            kui_ui::div(ui)
                .id_u64(peak_callout_eid(base))
                .absolute()
                .left(call_x)
                .top(call_y)
                .h(19.0)
                .px_pad(6.0)
                .rounded(5.0)
                .bg(peak_pill_bg)
                .border_1()
                .border_color(peak_pill_bdr)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, peak_lbl)
                        .text_size(10.5)
                        .font_medium()
                        .text_color(peak_pill_fg)
                        .whitespace_nowrap(),
                ),
        );
    }

    // Hover scrub tooltip with `pro_popover_presence` (0.20s enter / 0.15s leave + 5px settle)
    if tip_amt > 0.005 {
        let idx_f = scrub_x * 144.0;
        let tip_idx = max(0, min(SAMPLE_COUNT - 1, round(idx_f as f64) as i64));
        let tip_m = rem_1440(base_min + tip_idx * 10);
        let tip_val = if tip_idx < summary_samples.len { summary_samples[tip_idx] } else { 0.0 };
        var tip_lbl: u8[..48] = [];
        format(tip_lbl, format_clock_hhmm(tip_m), " · ", format_k(tip_val), " / min");
        let tip_bg = if p.dark { kui_ui::rgb(0x26262a) } else { kui_ui::rgb(0x18181b) };
        let dy = 5.0 * (1.0 - tip_amt);

        chart_hit = chart_hit.child(
            kui_ui::div(ui)
                .id_u64(hov_tip_eid(base))
                .absolute()
                .top(4.0 + dy)
                .right(8.0)
                .opacity(tip_amt)
                .h(20.0)
                .px_pad(7.0)
                .rounded(5.0)
                .bg(tip_bg)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, tip_lbl)
                        .text_size(11.0)
                        .font_medium()
                        .text_color(kgpui::white())
                        .whitespace_nowrap(),
                ),
        );
    }

    kui_ui::div(ui)
        .w_full()
        .h(CHART_H)
        .mt(14.0)
        .pr(right_pad)
        .flex_row()
        .child(
            kui_ui::div(ui)
                .relative()
                .w(who_col_w)
                .flex_none()
                .h_full()
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .right(10.0)
                        .top(lim_top)
                        .child(
                            kui_ui::text_el(ui, format_k(limit_tpm))
                                .text_size(11.0)
                                .font_medium()
                                .text_color(if health == LimitHealth.Over { p.red_ink } else { p.muted })
                                .whitespace_nowrap(),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .right(10.0)
                        .top(buf_top)
                        .child(
                            kui_ui::text_el(ui, format_k(limit_tpm * buffer))
                                .text_size(10.5)
                                .text_color(p.faint)
                                .whitespace_nowrap(),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .right(10.0)
                        .bottom(2.0)
                        .child(
                            kui_ui::text_el(ui, "0")
                                .text_size(10.5)
                                .text_color(p.faint)
                                .whitespace_nowrap(),
                        ),
                ),
        )
        .child(chart_hit)
}

fn build_axis_row(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    start_hour: i64,
    who_col_w: f32,
    right_pad: f32,
    chart_w: f32,
) -> kui_ui::El {
    let stride: i64 = if chart_w < 290.0 { 2 } else { 1 };
    var axis_ticks = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .h(26.0)
        .flex_row()
        .items_center()
        .justify_between()
        .overflow_hidden();

    var stp: i64 = 0;
    while stp < 8 {
        if stride == 1 || (stp % stride) == 0 {
            let hr = rem_24(start_hour + stp * 3);
            var h_s: u8[..8] = [];
            if hr < 10 { h_s.append("0"); }
            format(h_s, hr, ":00");
            axis_ticks = axis_ticks.child(
                kui_ui::text_el(ui, h_s)
                    .text_size(11.0)
                    .text_color(p.faint)
                    .whitespace_nowrap(),
            );
        }
        stp += 1;
    }

    kui_ui::div(ui)
        .w_full()
        .pr(right_pad)
        .flex_row()
        .child(kui_ui::div(ui).w(who_col_w).flex_none())
        .child(axis_ticks)
}

fn build_lanes_wrap(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    real_runs: const PlannedRun[:],
    anim_runs: const PlannedRun[:],
    smooth_offs: const f32[:],
    summary_samples: const f32[:],
    limit_tpm: f32,
    has_selected: bool,
    selected_id: const u8[:],
    has_hovered: bool,
    hovered_id: const u8[:],
    drag_active: bool,
    drag_run_idx: i64,
    any_lane_spot: f32,
    who_col_w: f32,
    right_pad: f32,
    chart_w: f32,
    card_w: f32,
    zh: bool,
    rm: bool,
) -> kui_ui::El {
    var lanes_wrap = kui_ui::div(ui)
        .id_u64(lanes_eid(base))
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Scheduled agent runs", "计划智能体运行轨道"))
        .relative()
        .w_full()
        .flex_col();

    let compact_who = card_w < 460.0;
    var idx: i64 = 0;
    while idx < anim_runs.len {
        let run = anim_runs[idx];
        let real_start = if idx < real_runs.len { real_runs[idx].start_min } else { run.start_min };
        let r_col = run_color(run.color_idx, p);
        let is_selected_row = has_selected && bytes_eq(selected_id, run.id);
        let is_hovered_row = has_hovered && bytes_eq(hovered_id, run.id);
        let is_dragged_row = drag_active && drag_run_idx == idx;
        let is_on = is_selected_row || is_hovered_row || is_dragged_row;

        let lane_spot = kui::pro_spring_f32(
            ui,
            spot_eid(base, run.id),
            if is_on { 1.0 } else { 0.0 },
            0.20,
        );
        let lane_opacity = 1.0 - any_lane_spot * (1.0 - lane_spot) * 0.42;

        let off_min = if idx < smooth_offs.len { smooth_offs[idx] } else { 0.0 };
        let span_min = visual_span_min(run);
        let left_frac = kui_ui::clampf(off_min / 1440.0, 0.0, 0.94);
        let target_w_frac = kui_ui::clampf(span_min / 1440.0, 0.05, max(0.05, 1.0 - left_frac));
        let width_frac = kui::pro_spring_f32(ui, bw_eid(base, run.id), target_w_frac, 0.28);

        var clamped_left_px = left_frac * chart_w;
        let min_bar_px: f32 = if chart_w < 280.0 { 30.0 } else { 36.0 };
        var bar_w_px = max(min_bar_px, width_frac * chart_w);
        if clamped_left_px + bar_w_px > chart_w {
            let avail_w = chart_w - clamped_left_px;
            if avail_w >= 24.0 {
                bar_w_px = avail_w;
            } else {
                bar_w_px = min(24.0, chart_w);
                clamped_left_px = max(0.0, chart_w - bar_w_px);
            }
        }
        let bar_pad_x: f32 = if bar_w_px < 40.0 { 4.0 } else { 6.0 };

        // Check whether this run contributes during an overflow window
        var s0 = floor((off_min / 10.0) as f64) as i64;
        var s1 = ceil(((off_min + span_min) / 10.0) as f64) as i64;
        if s0 < 0 { s0 = 0; }
        if s0 >= summary_samples.len { s0 = max(0, summary_samples.len - 1); }
        if s1 < s0 { s1 = s0; }
        if s1 >= summary_samples.len { s1 = max(0, summary_samples.len - 1); }
        var contributes_to_over = false;
        var si = s0;
        while si <= s1 && si < summary_samples.len {
            if summary_samples[si] > limit_tpm {
                contributes_to_over = true;
                break;
            }
            si += 1;
        }

        let bar_bg = if contributes_to_over {
            kui::pro_mix_color(r_col.opacity(0.14), p.red.opacity(0.20), 0.55)
        } else {
            r_col.opacity(0.11 + 0.11 * lane_spot)
        };
        let bar_border = if contributes_to_over {
            p.red.opacity(0.60)
        } else {
            r_col.opacity(0.36 + 0.28 * lane_spot)
        };
        let bar_fg = if contributes_to_over {
            p.red_ink
        } else {
            kui::pro_mix_color(r_col, p.ink, 0.28)
        };

        let clk_buf = format_clock_hhmm(real_start);
        let time_str: const u8[:] = if run.pinned_running {
            kui::tr(ui, "Running", "运行中")
        } else {
            clk_buf
        };
        let name_buf = display_name(run, zh);
        let av_seed = run_avatar_seed(run);

        let who_inner = kui_ui::div(ui)
            .w_full()
            .h(28.0)
            .px_pad(if compact_who { 6.0 } else { 8.0 })
            .flex_row()
            .items_center()
            .gap(if compact_who { 6.0 } else { 8.0 })
            .child(kui::agent_avatar(ui, av_seed, 18.0, r_col, run.pinned_running))
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .overflow_hidden()
                    .child(
                        kui_ui::text_el(ui, name_buf)
                            .text_size(if compact_who { 12.0 } else { 13.0 })
                            .text_color(if run.pinned_running { p.muted } else { p.ink })
                            .truncate(),
                    ),
            )
            .child(
                kui_ui::text_el(ui, time_str)
                    .flex_none()
                    .text_size(if compact_who { 11.0 } else { 12.0 })
                    .text_color(if is_on { r_col } else { p.muted })
                    .whitespace_nowrap(),
            );

        let who_pill = rlp_tactile(
            ui,
            who_btn_eid(base, run.id),
            name_buf,
            6.0,
            kgpui::transparent_black(),
            p.hover,
            kgpui::transparent_black(),
            p.line,
            is_selected_row,
            true,
            who_inner,
            p,
            rm,
        );

        var bar_aria: u8[..160] = [];
        let n_take = utf8_clip(name_buf, 80);
        if n_take > 0 { bar_aria.append(name_buf[0..n_take]); }
        format(bar_aria, " · ", time_str, " · ", format_k(run.peak_tpm), " / min");

        var bar_el = kui_ui::div(ui)
            .id_u64(bar_eid(base, run.id))
            .role(kgpui::Role.Button)
            .aria_label(bar_aria)
            .tab_index(0)
            .absolute()
            .top(8.0)
            .left(clamped_left_px)
            .w(bar_w_px)
            .h(18.0)
            .px_pad(bar_pad_x)
            .rounded(5.0)
            .bg(bar_bg)
            .border_1()
            .border_color(bar_border)
            .overflow_hidden()
            .focus_ring(p.focus)
            .flex_row()
            .items_center()
            .justify_end()
            .child(
                kui_ui::text_el(ui, format_k(run.peak_tpm))
                    .text_size(10.5)
                    .font_medium()
                    .text_color(bar_fg)
                    .whitespace_nowrap(),
            );
        if !run.pinned_running {
            bar_el = bar_el.cursor_ew_resize();
        } else {
            bar_el = bar_el.cursor_pointer();
        }

        var track_el = kui_ui::div(ui)
            .relative()
            .flex_1()
            .min_w_0()
            .h_full()
            .child(bar_el);

        if is_on && !run.pinned_running {
            track_el = track_el.child(
                kui_ui::div(ui)
                    .absolute()
                    .right(0.0)
                    .top(7.0)
                    .child(rlp_icon_btn(
                        ui,
                        rm_eid(base, run.id),
                        kui::tr(ui, "Remove scheduled run", "移除计划任务"),
                        kui::ProIcon.Close,
                        20.0,
                        false,
                        p,
                        rm,
                    )),
            );
        }

        let lane = kui_ui::div(ui)
            .id_u64(lane_eid(base, run.id))
            .w_full()
            .h(LANE_H)
            .pr(right_pad)
            .opacity(lane_opacity)
            .flex_row()
            .items_center()
            .child(
                kui_ui::div(ui)
                    .w(who_col_w)
                    .flex_none()
                    .pl(8.0)
                    .pr(2.0)
                    .child(who_pill),
            )
            .child(track_el);

        lanes_wrap = lanes_wrap.child(lane);
        idx += 1;
    }

    lanes_wrap
}

fn build_add_row(ui: kui_ui::Ui&, p: kui::ProPalette, base: u64, rm: bool) -> kui_ui::El {
    let add_btn = rlp_tactile(
        ui,
        add_run_eid(base),
        kui::tr(ui, "Add scheduled run", "添加定时任务"),
        5.0,
        kgpui::transparent_black(),
        p.chip_hover,
        kgpui::transparent_black(),
        p.line,
        false,
        false,
        kui_ui::div(ui)
            .h(24.0)
            .px_pad(6.0)
            .flex_row()
            .items_center()
            .gap(5.0)
            .child(kui::pro_icon(ui, kui::ProIcon.Plus, 12.5, p.muted))
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "Add run", "添加任务"))
                    .text_size(12.5)
                    .text_color(p.muted)
                    .whitespace_nowrap(),
            ),
        p,
        rm,
    );

    kui_ui::div(ui)
        .w_full()
        .h(32.0)
        .pl(12.0)
        .flex_row()
        .items_center()
        .child(add_btn)
}

fn build_footer(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    health: LimitHealth,
    limit_tpm: f32,
    buffer: f32,
    peak_tpm: f32,
    peak_min: i64,
    peak_pct: i64,
    zh: bool,
) -> kui_ui::El {
    let peak_clock = format_clock_hhmm(peak_min);
    let buf_pct = round((buffer * 100.0) as f64) as i64;
    var verdict: u8[..192] = [];
    if health == LimitHealth.Over {
        if zh {
            format(
                verdict,
                peak_clock,
                " 重叠峰值达 ",
                format_k(peak_tpm),
                " / 分钟，超出 ",
                format_k(limit_tpm),
                " 上限 — 请拖动时间条或点击“一键错峰”",
            );
        } else {
            format(
                verdict,
                "Overlapping runs exceed the ",
                format_k(limit_tpm),
                " / min limit at ",
                peak_clock,
                " (",
                format_k(peak_tpm),
                " peak) — drag a bar or click Spread out",
            );
        }
    } else if health == LimitHealth.Close {
        if zh {
            format(
                verdict,
                peak_clock,
                " 峰值达限额的 ",
                peak_pct,
                "% — 未触发限流，但高于 ",
                buf_pct,
                "% 安全缓冲线",
            );
        } else {
            format(
                verdict,
                "Peak reaches ",
                peak_pct,
                "% of the API limit at ",
                peak_clock,
                " — within ceiling, above ",
                buf_pct,
                "% safety buffer",
            );
        }
    } else {
        if zh {
            format(
                verdict,
                "全天任务平稳处于 ",
                buf_pct,
                "% 缓冲线内 — 最高峰为 ",
                peak_clock,
                " 的 ",
                format_k(peak_tpm),
                " / 分钟",
            );
        } else {
            format(
                verdict,
                "All runs stay below the ",
                buf_pct,
                "% buffer — daily peak is ",
                format_k(peak_tpm),
                " / min at ",
                peak_clock,
            );
        }
    }

    kui_ui::div(ui)
        .w_full()
        .px_pad(16.0)
        .py_pad(11.0)
        .mt(4.0)
        .border_t_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, verdict)
                        .text_size(12.0)
                        .text_color(if health == LimitHealth.Over { p.red_ink } else { p.muted })
                        .truncate(),
                ),
        )
}

// --- Interaction & Input Processing Helpers ---

fn key_is_left(name: const u8[:]) -> bool {
    bytes_eq_ci(name, "left") || bytes_eq_ci(name, "arrowleft")
}

fn key_is_right(name: const u8[:]) -> bool {
    bytes_eq_ci(name, "right") || bytes_eq_ci(name, "arrowright")
}

fn key_is_remove(name: const u8[:]) -> bool {
    bytes_eq_ci(name, "backspace") || bytes_eq_ci(name, "delete")
}

fn hit_any_rm_button(runs: const PlannedRun[:], ui: kui_ui::Ui&, base: u64, x: f32, y: f32) -> bool {
    var idx: i64 = 0;
    while idx < runs.len {
        let rb = ui.bounds_of(rm_eid(base, runs[idx].id));
        if point_in_bounds(rb, x, y) { return true; }
        idx += 1;
    }
    false
}

fn hit_bar_index(runs: const PlannedRun[:], ui: kui_ui::Ui&, base: u64, x: f32, y: f32) -> i64 {
    var idx: i64 = 0;
    while idx < runs.len {
        let bb = ui.bounds_of(bar_eid(base, runs[idx].id));
        if point_in_bounds(bb, x, y) { return idx; }
        idx += 1;
    }
    -1
}

fn find_hovered_lane_idx(runs: const PlannedRun[:], ui: kui_ui::Ui&, base: u64) -> i64 {
    let mx = ui.mouse_pos.x;
    let my = ui.mouse_pos.y;
    var idx: i64 = 0;
    while idx < runs.len {
        let rid = runs[idx].id;
        if ui.is_hovered(lane_eid(base, rid))
            || ui.is_hovered(who_btn_eid(base, rid))
            || ui.is_hovered(bar_eid(base, rid))
            || ui.is_hovered(rm_eid(base, rid))
        {
            return idx;
        }
        let lb = ui.bounds_of(lane_eid(base, rid));
        if point_in_bounds(lb, mx, my) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn find_focused_run_idx(runs: const PlannedRun[:], ui: const kui_ui::Ui&, base: u64) -> i64 {
    var idx: i64 = 0;
    while idx < runs.len {
        let rid = runs[idx].id;
        if ui.is_focused(bar_eid(base, rid)) || ui.is_focused(who_btn_eid(base, rid)) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn process_interactions(
    m: RateLimitPlanner&,
    ui: kui_ui::Ui&,
    base: u64,
    chart_w: f32,
    zh: bool,
    rm: bool,
) {
    let base_min = rem_24(m.start_hour) * 60;
    let eid_load = load_runs_eid(base);
    let eid_spread = spread_eid(base);
    let eid_add = add_run_eid(base);
    let eid_chart = chart_hit_eid(base);

    // 1. Empty state CTA ("Load 4-agent schedule")
    if (m.empty || m.runs.len == 0) && ui.was_clicked(eid_load) {
        m.empty = false;
        load_default_overlapping_runs(m.runs);
        push_event(m, RateLimitPlannerEvent.RunsChanged { run_count: m.runs.len });
        return;
    }

    if m.loading || m.empty || m.runs.len == 0 {
        m.has_hover_chart_frac = false;
        m.has_hovered = false;
        m.drag_active = false;
        m.drag_run_idx = -1;
        return;
    }

    // 2. Top-level buttons: Spread out, Add run, Remove run
    if ui.was_clicked(eid_spread) {
        spread_out(m, zh);
    }
    if ui.was_clicked(eid_add) {
        add_run(m);
    }

    var removed_any = false;
    var r_idx: i64 = 0;
    while r_idx < m.runs.len {
        let rid = m.runs[r_idx].id;
        if !m.runs[r_idx].pinned_running && ui.was_clicked(rm_eid(base, rid)) {
            let _ = remove_run(m, rid);
            removed_any = true;
            break;
        }
        r_idx += 1;
    }
    if removed_any && m.runs.len == 0 {
        m.has_hover_chart_frac = false;
        return;
    }

    // 3. Who-pill clicks (toggle selection on/off, matching Rust L1509-1518)
    var w_idx: i64 = 0;
    while w_idx < m.runs.len {
        let rid = m.runs[w_idx].id;
        if ui.was_clicked(who_btn_eid(base, rid)) {
            if m.has_selected && bytes_eq(m.selected_id, rid) {
                m.has_selected = false;
                m.selected_id.resize(0);
                push_event(m, RateLimitPlannerEvent.SelectedChanged {
                    has_selected: false,
                    selected_id: [],
                });
            } else {
                m.has_selected = true;
                m.selected_id = rid;
                push_event(m, RateLimitPlannerEvent.SelectedChanged {
                    has_selected: true,
                    selected_id: rid,
                });
            }
            break;
        }
        w_idx += 1;
    }

    // 4. Real mouse bar dragging (10-min snap, matching Rust L1349-1387 & L1573-1589)
    let chart_b = ui.bounds_of(eid_chart);
    let slot_w = if chart_b.size.width > 40.0 { chart_b.size.width } else { max(40.0, chart_w) };
    var bar_down_handled = false;

    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 {
            if !hit_any_rm_button(m.runs, ui, base, ev.x, ev.y) {
                let hit_i = hit_bar_index(m.runs, ui, base, ev.x, ev.y);
                if hit_i >= 0 && hit_i < m.runs.len {
                    bar_down_handled = true;
                    let rid = m.runs[hit_i].id;
                    m.has_selected = true;
                    m.selected_id = rid;
                    push_event(m, RateLimitPlannerEvent.SelectedChanged {
                        has_selected: true,
                        selected_id: rid,
                    });
                    ui.set_focus(bar_eid(base, rid), false);
                    if !m.runs[hit_i].pinned_running {
                        m.drag_active = true;
                        m.drag_run_idx = hit_i;
                        m.drag_origin_x = ev.x;
                        m.drag_initial_offset_min = rem_1440(m.runs[hit_i].start_min - base_min);
                    } else {
                        m.drag_active = false;
                        m.drag_run_idx = -1;
                    }
                }
            }
        } else if ev.kind == kui_ui::UiEventKind.MouseMove {
            if m.drag_active && m.drag_run_idx >= 0 && m.drag_run_idx < m.runs.len {
                let di = m.drag_run_idx;
                if !m.runs[di].pinned_running {
                    let dx = ev.x - m.drag_origin_x;
                    let d_min = (dx / slot_w) * 1440.0;
                    let max_off = max(30.0, 1440.0 - visual_span_min(m.runs[di]));
                    let raw = (m.drag_initial_offset_min + d_min) / 10.0;
                    let snapped = kui_ui::clampf((round(raw as f64) as f32) * 10.0, 0.0, max_off) as i64;
                    let next_min = rem_1440(base_min + snapped);
                    if m.runs[di].start_min != next_min {
                        m.runs[di].start_min = next_min;
                        push_event(m, RateLimitPlannerEvent.RunsChanged { run_count: m.runs.len });
                        ui.request_animation_frame();
                    }
                }
            }
        } else if ev.kind == kui_ui::UiEventKind.MouseUp && ev.button == 1 {
            if m.drag_active {
                m.drag_active = false;
                m.drag_run_idx = -1;
                ui.request_animation_frame();
            }
        }
        ev_i += 1;
    }

    if m.drag_active && !ui.mouse_down_left {
        m.drag_active = false;
        m.drag_run_idx = -1;
    }

    // Keyboard activation of a bar (`Enter`/`Space`) selects it without toggling off
    if !bar_down_handled {
        var bi: i64 = 0;
        while bi < m.runs.len {
            let rid = m.runs[bi].id;
            if ui.was_clicked(bar_eid(base, rid)) {
                if !m.has_selected || !bytes_eq(m.selected_id, rid) {
                    m.has_selected = true;
                    m.selected_id = rid;
                    push_event(m, RateLimitPlannerEvent.SelectedChanged {
                        has_selected: true,
                        selected_id: rid,
                    });
                }
                break;
            }
            bi += 1;
        }
    }

    // 5. Keyboard navigation on focused/selected run bar (`Left`/`Right` ±15m, Shift ±60m, `Backspace`/`Delete` remove)
    var kbd_target_idx = find_focused_run_idx(m.runs, ui, base);
    if kbd_target_idx < 0
        && m.has_selected
        && !ui.is_focused(eid_spread)
        && !ui.is_focused(eid_add)
        && (ui.focused_eid == 0 || ui.is_focused(base) || ui.is_focused(lanes_eid(base)))
    {
        kbd_target_idx = find_run_index(m.runs, m.selected_id);
    }
    if kbd_target_idx >= 0 && kbd_target_idx < m.runs.len {
        var ke_i: i64 = 0;
        while ke_i < ui.events.len {
            let kev = ui.events[ke_i];
            if kev.kind == kui_ui::UiEventKind.KeyDown {
                let kname = ui.event_key_name(kev);
                let step: i64 = if kev.shift { 60 } else { 15 };
                if kbd_target_idx >= 0 && kbd_target_idx < m.runs.len {
                    let target_id = m.runs[kbd_target_idx].id;
                    let target_pinned = m.runs[kbd_target_idx].pinned_running;
                    if key_is_left(kname) {
                        let _ = shift_run(m, target_id, -step);
                    } else if key_is_right(kname) {
                        let _ = shift_run(m, target_id, step);
                    } else if key_is_remove(kname) && !target_pinned {
                        let _ = remove_run(m, target_id);
                        kbd_target_idx = -1;
                    }
                }
            }
            ke_i += 1;
        }
    }

    // 6. Lane hover spotlight (`hovered_id`, matching Rust L1529-1536)
    let hov_idx = find_hovered_lane_idx(m.runs, ui, base);
    if hov_idx >= 0 && hov_idx < m.runs.len {
        m.has_hovered = true;
        m.hovered_id = m.runs[hov_idx].id;
    } else {
        m.has_hovered = false;
        m.hovered_id.resize(0);
    }

    // 7. Chart hover scrubbing (`hover_chart_frac` + `scrub_slide`, matching Rust L1280-1298)
    let mx = ui.mouse_pos.x;
    let my = ui.mouse_pos.y;
    if !m.drag_active && point_in_bounds(chart_b, mx, my) && chart_b.size.width > 8.0 {
        let frac = kui_ui::clamp01((mx - chart_b.origin.x) / chart_b.size.width);
        if !m.has_hover_chart_frac {
            m.scrub_slide = kui_ui::slide_snappy(frac);
        } else {
            m.scrub_slide.set(frac, rm);
        }
        m.has_hover_chart_frac = true;
        m.hover_chart_frac = frac;
    } else {
        m.has_hover_chart_frac = false;
    }
}

// --- Main Render Pipeline (1:1 Rust Parity) ---

fn render(m: RateLimitPlanner&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = is_zh(ui);
    let now = kui_ui::now_secs();
    if m.started_at_secs < 0.0 || now < m.started_at_secs {
        m.started_at_secs = now;
    }

    let base = root_eid(m.id_str);
    let eid_card = card_eid(base);
    let eid_chart = chart_hit_eid(base);

    // 1. Responsive width sensing (`1280x760` desktop -> `390x760` mobile with ZERO overflow!)
    let same_vp = m.last_viewport_w > 0.5 && abs(m.last_viewport_w - ui.viewport_w) < 0.5;
    m.last_viewport_w = ui.viewport_w;
    let measured_card = ui.bounds_of(eid_card).size.width;
    let card_w: f32 = if same_vp && measured_card > 40.0 {
        max(260.0, min(measured_card, ui.viewport_w))
    } else if ui.viewport_w > 40.0 {
        max(260.0, min(CARD_MAX_W, ui.viewport_w))
    } else {
        max(260.0, m.measured_card_w)
    };
    if abs(card_w - m.measured_card_w) > 1.0 {
        m.measured_card_w = card_w;
        ui.request_animation_frame();
    }

    let who_col_w: f32 = if card_w < 460.0 {
        154.0
    } else if card_w < 580.0 {
        178.0
    } else {
        WHO_COL_W
    };
    let right_pad: f32 = if card_w < 460.0 { 12.0 } else { 16.0 };
    let est_chart_w = max(80.0, card_w - 2.0 - who_col_w - right_pad);
    let chart_b = ui.bounds_of(eid_chart);
    let chart_w: f32 = if same_vp && chart_b.size.width > 40.0 {
        chart_b.size.width
    } else {
        est_chart_w
    };
    if abs(chart_w - m.measured_chart_w) > 1.0 {
        m.measured_chart_w = chart_w;
        ui.request_animation_frame();
    }

    // 2. Process all interactions (empty CTA, buttons, drag, keyboard, hover, scrub)
    process_interactions(m, ui, base, chart_w, zh, rm);

    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { p.panel };
    let card_border = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.10) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.06) };

    // 3. Loading skeleton view
    if m.loading {
        if !rm { ui.request_animation_frame(); }
        let elapsed_ms = max(0.0, (now - m.started_at_secs) * 1000.0);
        let phase = frac_f32((elapsed_ms / 1400.0) as f32);
        return build_loading_view(ui, p, base, eid_card, card_bg, card_border, card_w, phase);
    }

    // 4. Empty schedule view (with "Load 4-agent schedule" CTA)
    if m.empty || m.runs.len == 0 {
        return build_empty_view(ui, p, base, eid_card, card_bg, card_border, rm);
    }

    // Live RAF pulse for pinned running agent avatars
    var any_pinned = false;
    var pi: i64 = 0;
    while pi < m.runs.len {
        if m.runs[pi].pinned_running {
            any_pinned = true;
            break;
        }
        pi += 1;
    }
    if any_pinned && !rm {
        ui.request_animation_frame();
    }

    // 5. Smoothly glide bars & aggregate curve (`0.01s` while actively dragging, `0.38s` settle)
    let base_min = rem_24(m.start_hour) * 60;
    var anim_runs: PlannedRun[..24] = [];
    copy_runs_into(anim_runs, m.runs);
    var smooth_offs: f32[..24] = [];
    smooth_offs.resize(anim_runs.len, 0.0);

    var ai: i64 = 0;
    while ai < anim_runs.len {
        let target_off = rem_1440(anim_runs[ai].start_min - base_min) as f32;
        let secs: f32 = if m.drag_active && m.drag_run_idx == ai { 0.01 } else { 0.38 };
        let sm_off = kui::pro_spring_f32(ui, roff_eid(base, anim_runs[ai].id), target_off, secs);
        smooth_offs[ai] = sm_off;
        anim_runs[ai].start_min = rem_1440(base_min + (round(sm_off as f64) as i64));
        ai += 1;
    }

    // 6. Compute aggregate 24-hour curve summary from animated runs
    let cur_summary = compute_load_summary(anim_runs, m.start_hour, m.limit_tpm, m.buffer);
    let peak_pct = round(((cur_summary.peak_tpm / max(1.0, m.limit_tpm)) * 100.0) as f64) as i64;
    let total_m: f64 = cur_summary.total_tokens / 1000000.0;
    let y_max = max(1000.0, max(m.limit_tpm * 1.28, cur_summary.peak_tpm * 1.12));

    // 7. Active single-run curve overlay + scrub & spotlight springs
    var has_active = false;
    var active_id: u8[..48] = [];
    if m.has_hovered {
        has_active = true;
        active_id = m.hovered_id;
    } else if m.has_selected {
        has_active = true;
        active_id = m.selected_id;
    }
    if has_active {
        m.has_last_active = true;
        m.last_active_id = active_id;
    }

    let sel_curve_alpha = kui::pro_spring_f32(
        ui,
        sel_curve_eid(base),
        if has_active { 0.88 } else { 0.0 },
        0.20,
    );

    var sel_run_idx: i64 = -1;
    if has_active {
        sel_run_idx = find_run_index(anim_runs, active_id);
    } else if sel_curve_alpha > 0.01 && m.has_last_active {
        sel_run_idx = find_run_index(anim_runs, m.last_active_id);
    }

    var has_sel_curve = false;
    var sel_color = p.blue;
    var sel_samples: f32[145] = [0.0; 145];
    if sel_run_idx >= 0 && sel_run_idx < anim_runs.len {
        has_sel_curve = true;
        sel_color = run_color(anim_runs[sel_run_idx].color_idx, p);
        var si: i64 = 0;
        while si < SAMPLE_COUNT {
            let mm = rem_1440(base_min + si * 10) as f32;
            sel_samples[si] = load_at_minute(anim_runs[sel_run_idx], mm);
            si += 1;
        }
    }

    let scrub_raw, scrub_moving = m.scrub_slide.value(rm);
    if scrub_moving {
        ui.request_animation_frame();
    }
    let scrub_x = kui_ui::clamp01(scrub_raw);
    let scrub_alpha = kui::pro_spring_f32(
        ui,
        scrub_alpha_eid(base),
        if m.has_hover_chart_frac { 1.0 } else { 0.0 },
        0.16,
    );
    let tip_amt = kui::pro_phase(ui, hov_tip_eid(base), m.has_hover_chart_frac, 0.20, 0.15);
    let any_lane_spot = kui::pro_spring_f32(
        ui,
        any_spot_eid(base),
        if has_active { 1.0 } else { 0.0 },
        0.20,
    );

    // 8. Build card sections
    let title_str: const u8[:] = if zh && m.title_zh.len > 0 { m.title_zh } else { m.title };
    let header = build_header(
        ui,
        p,
        base,
        title_str,
        m.runs.len,
        total_m,
        m.limit_tpm,
        cur_summary.health,
        peak_pct,
        card_bg,
        rm,
    );

    let chart_row = build_chart_row(
        ui,
        p,
        base,
        cur_summary.samples,
        cur_summary.peak_tpm,
        cur_summary.peak_min,
        cur_summary.health,
        has_sel_curve,
        sel_color,
        sel_samples,
        sel_curve_alpha,
        base_min,
        m.limit_tpm,
        m.buffer,
        y_max,
        who_col_w,
        right_pad,
        chart_w,
        m.has_hover_chart_frac,
        scrub_x,
        scrub_alpha,
        tip_amt,
        card_bg,
    );

    let axis_row = build_axis_row(ui, p, m.start_hour, who_col_w, right_pad, chart_w);

    let lanes_wrap = build_lanes_wrap(
        ui,
        p,
        base,
        m.runs,
        anim_runs,
        smooth_offs,
        cur_summary.samples,
        m.limit_tpm,
        m.has_selected,
        m.selected_id,
        m.has_hovered,
        m.hovered_id,
        m.drag_active,
        m.drag_run_idx,
        any_lane_spot,
        who_col_w,
        right_pad,
        chart_w,
        card_w,
        zh,
        rm,
    );

    let add_row = build_add_row(ui, p, base, rm);

    let footer = build_footer(
        ui,
        p,
        cur_summary.health,
        m.limit_tpm,
        m.buffer,
        cur_summary.peak_tpm,
        cur_summary.peak_min,
        peak_pct,
        zh,
    );

    var card = kui_ui::div(ui)
        .id_u64(eid_card)
        .relative()
        .w_full()
        .max_w(CARD_MAX_W)
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(card_border)
        .shadow(rlp_card_shadow(p.dark))
        .flex_col()
        .child(header)
        .child(chart_row)
        .child(axis_row)
        .child(lanes_wrap)
        .child(add_row)
        .child(footer);

    // 9. Overlay timed toast banner (still expires under reduced motion, ZERO height push!)
    if m.toast_active {
        let toast_el = kui::pro_timed_toast(ui, toast_eid(base), m.toast_timer, m.toast_msg);
        let eff_now = if m.toast_timer.hover_start >= 0.0 { m.toast_timer.hover_start } else { kui_ui::now_secs() };
        if (eff_now - m.toast_timer.started - m.toast_timer.paused) >= 2.60 {
            m.toast_active = false;
        } else {
            card = card.child(toast_el.max_w(max(160.0, card_w - 32.0)));
        }
    }

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .py_pad(14.0)
        .flex_row()
        .justify_center()
        .child(card)
}

// Legacy argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, m: RateLimitPlanner&) -> kui_ui::El {
    render(m, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: RateLimitPlanner[16] = [RateLimitPlanner {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("rate-limit-planner"); }
    var out: u8[..48] = [];
    format(out, "rate-limit-planner-", slot);
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let inst .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        inst = new(sid);
    }
    inst.render(ui)
}

// Backwards-compatible functional entry point.
fn render_rate_limit_planner(ui: kui_ui::Ui&, id_name: const u8[:]) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let inst .= previews[slot];
    if kui_ui::begin_demo(ui, id_name) {
        inst = new(id_name);
    }
    inst.render(ui)
}
