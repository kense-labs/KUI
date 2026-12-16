// FanOutGrid — Dense live worker matrix for fan-out batch jobs with hover inspection,
// dynamic responsive matrix geometry, rolling telemetry, status filter tray, and retry.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, and interaction pure-K port of upstream KUI:
//   - registry/src/components/fan_out_grid.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs (L1162-1170)

namespace kui_fan_out_grid;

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
import primitives.brand_mark;
import components.pro_chrome;

// --- Constants & Capacity Limits ---

const DEFAULT_PANEL_W: f32 = 608.0;
const PANEL_PAD_X: f32 = 14.0;
const PANEL_PAD_TOP: f32 = 12.0;
const PANEL_PAD_BOTTOM: f32 = 10.0;
const PANEL_GAP: f32 = 10.0;
const FOOT_H: f32 = 22.0;
const CELL_SIDE: f32 = 11.5;
const CELL_GAP: f32 = 3.0;
const TIP_W: f32 = 252.0;
const TAU: f32 = 6.2831853;

const MAX_TASKS: i64 = 320;
const MAX_EVENT_RETRY_IDS: i64 = 128;
const MAX_EVENTS: i64 = 16;

const FAN_OUT_MARK_SVG: const u8[:] = "<circle cx=\"3\" cy=\"8\" r=\"1.9\" fill=\"currentColor\"></circle><rect x=\"10.2\" y=\"1.6\" width=\"3.6\" height=\"3.6\" rx=\"1\" fill=\"currentColor\" opacity=\"0.9\"></rect><rect x=\"10.2\" y=\"6.2\" width=\"3.6\" height=\"3.6\" rx=\"1\" fill=\"currentColor\" opacity=\"0.6\"></rect><rect x=\"10.2\" y=\"10.8\" width=\"3.6\" height=\"3.6\" rx=\"1\" fill=\"currentColor\" opacity=\"0.3\"></rect><path d=\"M4.9 8H7c.6 0 .9-.3 1-.9l.4-2.4c.1-.6.4-.9 1-.9h.6M4.9 8h5.1M4.9 8H7c.6 0 .9.3 1 .9l.4 2.4c.1.6.4.9 1 .9h.6\" stroke=\"currentColor\" stroke-width=\"1.1\" stroke-linecap=\"round\"></path>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:fan_out_grid:slot0",  "demo:fan_out_grid:slot1",
    "demo:fan_out_grid:slot2",  "demo:fan_out_grid:slot3",
    "demo:fan_out_grid:slot4",  "demo:fan_out_grid:slot5",
    "demo:fan_out_grid:slot6",  "demo:fan_out_grid:slot7",
    "demo:fan_out_grid:slot8",  "demo:fan_out_grid:slot9",
    "demo:fan_out_grid:slot10", "demo:fan_out_grid:slot11",
    "demo:fan_out_grid:slot12", "demo:fan_out_grid:slot13",
    "demo:fan_out_grid:slot14", "demo:fan_out_grid:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in fan_out_grid.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "fan-out-grid" })
}

fn loading_eid(base: u64) -> u64 { eid_key(base, "loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "empty") }
fn empty_load_eid(base: u64) -> u64 { eid_key(base, "empty-load") }
fn panel_eid(base: u64) -> u64 { eid_key(base, "panel") }
fn grid_eid(base: u64) -> u64 { eid_key(base, "grid") }
fn legend_eid(base: u64) -> u64 { eid_key(base, "legend") }
fn done_num_eid(base: u64) -> u64 { eid_key(base, "done-num") }
fn cost_num_eid(base: u64) -> u64 { eid_key(base, "cost-num") }
fn retry_btn_eid(base: u64) -> u64 { eid_key(base, "retry-btn") }
fn retry_pres_eid(base: u64) -> u64 { eid_key(base, "retry-pres") }
fn tip_pop_eid(base: u64) -> u64 { eid_key(base, "cell-tip-pop") }
fn tip_card_eid(base: u64) -> u64 { eid_key(base, "cell-tip-card") }

fn status_slug(st: FanOutStatus) -> const u8[:] {
    match st {
        Done => "done",
        Running => "running",
        Retrying => "retrying",
        Failed => "failed",
        Queued => "queued",
    }
}

fn filter_eid(base: u64, st: FanOutStatus) -> u64 {
    match st {
        Done => eid_key(base, "flt-done"),
        Running => eid_key(base, "flt-running"),
        Retrying => eid_key(base, "flt-retrying"),
        Failed => eid_key(base, "flt-failed"),
        Queued => eid_key(base, "flt-queued"),
    }
}

fn filter_dim_eid(base: u64, st: FanOutStatus) -> u64 {
    match st {
        Done => eid_key(base, "flt-dim-done"),
        Running => eid_key(base, "flt-dim-running"),
        Retrying => eid_key(base, "flt-dim-retrying"),
        Failed => eid_key(base, "flt-dim-failed"),
        Queued => eid_key(base, "flt-dim-queued"),
    }
}

// --- UTF-8 Safe Bounded Buffer, String & Math Helpers ---

fn utf8_clip(src: const u8[:], cap: i64) -> i64 {
    var n = min(src.len, cap);
    while n > 0 && n < src.len && (src[n] & 0xc0) == 0x80 {
        n -= 1;
    }
    n
}

fn buf24(src: const u8[:]) -> u8[..24] {
    var out: u8[..24] = [];
    let n = utf8_clip(src, 24);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf32(src: const u8[:]) -> u8[..32] {
    var out: u8[..32] = [];
    let n = utf8_clip(src, 32);
    if n > 0 { out.append(src[0..n]); }
    out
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

fn buf80(src: const u8[:]) -> u8[..80] {
    var out: u8[..80] = [];
    let n = utf8_clip(src, 80);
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

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

fn fog_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// --- Public Data Types, Status Colors & Builders (1:1 Rust Parity) ---

// Execution state of a single worker cell in `FanOutGrid`.
enum FanOutStatus {
    Queued,
    Running,
    Retrying,
    Done,
    Failed,
}

fn status_label(ui: const kui_ui::Ui&, st: FanOutStatus) -> const u8[:] {
    match st {
        Queued => kui::tr(ui, "Queued", "排队中"),
        Running => kui::tr(ui, "Running", "运行中"),
        Retrying => kui::tr(ui, "Retrying", "重试中"),
        Done => kui::tr(ui, "Done", "已完成"),
        Failed => kui::tr(ui, "Failed", "失败"),
    }
}

fn status_legend_word(ui: const kui_ui::Ui&, st: FanOutStatus) -> const u8[:] {
    match st {
        Queued => kui::tr(ui, "queued", "排队"),
        Running => kui::tr(ui, "running", "运行中"),
        Retrying => kui::tr(ui, "retrying", "重试中"),
        Done => kui::tr(ui, "done", "已完成"),
        Failed => kui::tr(ui, "failed", "失败"),
    }
}

struct StatusColors {
    bg: kgpui::Hsla,
    edge: kgpui::Hsla,
    ink: kgpui::Hsla,
}

fn status_colors(status: FanOutStatus, p: kui::ProPalette) -> StatusColors {
    if p.dark {
        match status {
            Queued => StatusColors {
                bg: kgpui::hsla(0.0, 0.0, 1.0, 0.095),
                edge: kgpui::hsla(0.0, 0.0, 1.0, 0.16),
                ink: p.muted,
            },
            Running => StatusColors {
                bg: p.blue.opacity(0.46),
                edge: p.blue.opacity(0.74),
                ink: kui_ui::rgb(0x8bcbfe),
            },
            Retrying => StatusColors {
                bg: p.orange.opacity(0.46),
                edge: p.orange.opacity(0.74),
                ink: p.amber_ink,
            },
            Done => StatusColors {
                bg: p.green.opacity(0.44),
                edge: p.green.opacity(0.66),
                ink: kui_ui::rgb(0x5fc88a),
            },
            Failed => StatusColors {
                bg: p.red.opacity(0.48),
                edge: p.red.opacity(0.76),
                ink: p.red_ink,
            },
        }
    } else {
        match status {
            Queued => StatusColors {
                bg: kgpui::hsla(240.0 / 360.0, 0.05, 0.12, 0.075),
                edge: kgpui::hsla(0.0, 0.0, 0.0, 0.13),
                ink: p.muted,
            },
            Running => StatusColors {
                bg: kgpui::hsla(215.0 / 360.0, 1.0, 0.48, 0.34),
                edge: kgpui::hsla(215.0 / 360.0, 1.0, 0.44, 0.56),
                ink: p.accent_info,
            },
            Retrying => StatusColors {
                bg: kgpui::hsla(37.0 / 360.0, 1.0, 0.50, 0.36),
                edge: p.orange.opacity(0.62),
                ink: p.amber_ink,
            },
            Done => StatusColors {
                bg: p.green.opacity(0.40),
                edge: p.green.opacity(0.58),
                ink: kgpui::hsla(142.0 / 360.0, 1.0, 0.25, 0.88),
            },
            Failed => StatusColors {
                bg: kgpui::hsla(11.0 / 360.0, 1.0, 0.48, 0.35),
                edge: p.red.opacity(0.64),
                ink: kgpui::hsla(10.0 / 360.0, 1.0, 0.42, 0.86),
            },
        }
    }
}

// One individual task cell rendered inside `FanOutGrid` (1:1 Rust `FanOutTask`).
struct FanOutTask {
    id: u8[..32] = [],
    label: u8[..48] = [],
    has_label_zh: bool = false,
    label_zh: u8[..48] = [],
    status: FanOutStatus = FanOutStatus.Queued,
    has_worker: bool = false,
    worker: u8[..24] = [],
    has_start: bool = false,
    start_ms: i64 = 0,
    has_end: bool = false,
    end_ms: i64 = 0,
    has_cost: bool = false,
    cost: f64 = 0.0,
    attempts: i64 = 1,
    has_result: bool = false,
    result: u8[..80] = [],
    has_result_zh: bool = false,
    result_zh: u8[..80] = [],
    has_error: bool = false,
    error: u8[..80] = [],
    has_error_zh: bool = false,
    error_zh: u8[..80] = [],
}

fn task_new(id: const u8[:], label: const u8[:]) -> FanOutTask {
    FanOutTask {
        id: buf32(id),
        label: buf48(label),
        status: FanOutStatus.Queued,
        attempts: 1,
        ..
    }
}

// Rust-style overloaded constructor `new(id, label)` for `FanOutTask`.
fn new(id: const u8[:], label: const u8[:]) -> FanOutTask {
    task_new(id, label)
}

fn with_label_zh(tk: FanOutTask, label_zh: const u8[:]) -> FanOutTask {
    var out = tk;
    out.label_zh = buf48(label_zh);
    out.has_label_zh = label_zh.len > 0;
    out
}

fn with_status(tk: FanOutTask, status: FanOutStatus) -> FanOutTask {
    var out = tk;
    out.status = status;
    out
}

fn with_worker(tk: FanOutTask, worker: const u8[:]) -> FanOutTask {
    var out = tk;
    out.worker = buf24(worker);
    out.has_worker = worker.len > 0;
    out
}

fn with_timing(tk: FanOutTask, start_ms: i64, end_ms: i64) -> FanOutTask {
    var out = tk;
    out.has_start = true;
    out.start_ms = max(0, start_ms);
    out.has_end = true;
    out.end_ms = max(0, end_ms);
    out
}

fn with_start_ms(tk: FanOutTask, start_ms: i64) -> FanOutTask {
    var out = tk;
    out.has_start = true;
    out.start_ms = max(0, start_ms);
    out
}

fn with_end_ms(tk: FanOutTask, end_ms: i64) -> FanOutTask {
    var out = tk;
    out.has_end = true;
    out.end_ms = max(0, end_ms);
    out
}

fn with_cost(tk: FanOutTask, cost: f64) -> FanOutTask {
    var out = tk;
    out.has_cost = true;
    out.cost = cost;
    out
}

fn with_attempts(tk: FanOutTask, attempts: i64) -> FanOutTask {
    var out = tk;
    out.attempts = max(1, attempts);
    out
}

fn with_result(tk: FanOutTask, result: const u8[:]) -> FanOutTask {
    var out = tk;
    out.result = buf80(result);
    out.has_result = result.len > 0;
    out
}

fn with_result_zh(tk: FanOutTask, result_zh: const u8[:]) -> FanOutTask {
    var out = tk;
    out.result_zh = buf80(result_zh);
    out.has_result_zh = result_zh.len > 0;
    out
}

fn with_error(tk: FanOutTask, err_msg: const u8[:]) -> FanOutTask {
    var out = tk;
    out.error = buf80(err_msg);
    out.has_error = err_msg.len > 0;
    out
}

fn with_error_zh(tk: FanOutTask, err_zh: const u8[:]) -> FanOutTask {
    var out = tk;
    out.error_zh = buf80(err_zh);
    out.has_error_zh = err_zh.len > 0;
    out
}

fn display_label(tk: const FanOutTask&, zh: bool) -> const u8[:] {
    if zh && tk.has_label_zh { return tk.label_zh; }
    tk.label
}

fn display_result(tk: const FanOutTask&, zh: bool) -> const u8[:], bool {
    if !tk.has_result { return "", false; }
    if zh && tk.has_result_zh { return tk.result_zh, true; }
    return tk.result, true;
}

fn display_error(tk: const FanOutTask&, zh: bool) -> const u8[:], bool {
    if !tk.has_error { return "", false; }
    if zh && tk.has_error_zh { return tk.error_zh, true; }
    return tk.error, true;
}

// --- Aggregated Telemetry & Dynamic Matrix Geometry (1:1 Rust Parity) ---

struct FanOutCounts {
    queued: i64 = 0,
    running: i64 = 0,
    retrying: i64 = 0,
    done: i64 = 0,
    failed: i64 = 0,
    total: i64 = 0,
    total_cost: f64 = 0.0,
    has_eta: bool = false,
    eta_secs: i64 = 0,
    has_finished: bool = false,
    finished_secs: i64 = 0,
}

// Compute aggregate counts, USD spend, and remaining-time estimate for an arbitrary task slice.
// Pass `workers <= 0` for `None` (falls back to `max(1, running + retrying)`).
fn compute_fan_out_counts(
    tasks_in: const FanOutTask[:],
    workers: i64 = 0,
    now_ms: i64 = 0,
) -> FanOutCounts {
    var c = FanOutCounts {
        total: tasks_in.len,
        ..
    };
    var dur_sum_ms: i64 = 0;
    var dur_count: i64 = 0;
    var max_end_ms: i64 = 0;

    var idx: i64 = 0;
    while idx < tasks_in.len {
        let tk .= tasks_in[idx];
        match tk.status {
            Queued => { c.queued += 1; },
            Running => { c.running += 1; },
            Retrying => { c.retrying += 1; },
            Done => { c.done += 1; },
            Failed => { c.failed += 1; },
        }
        if tk.has_cost && is_finite(tk.cost) {
            c.total_cost += tk.cost;
        }
        if (tk.status == FanOutStatus.Done || tk.status == FanOutStatus.Failed)
            && tk.has_start
            && tk.has_end
            && tk.end_ms >= tk.start_ms
        {
            dur_sum_ms += tk.end_ms - tk.start_ms;
            dur_count += 1;
            if tk.end_ms > max_end_ms {
                max_end_ms = tk.end_ms;
            }
        }
        idx += 1;
    }

    let remaining = c.queued + c.running + c.retrying;
    if c.total > 0 && remaining == 0 {
        let end_ref = max(max_end_ms, now_ms);
        c.has_finished = true;
        c.finished_secs = max(1, floor(end_ref / 1000.0 + 0.5) as i64);
    } else if remaining > 0 && dur_count >= 3 {
        let avg_ms: f64 = (dur_sum_ms as f64) / dur_count;
        let slot_count = if workers > 0 { workers } else { max(1, c.running + c.retrying) };
        let active_slots: f64 = max(1, slot_count);
        let rem_ms: f64 = (remaining * avg_ms) / active_slots;
        c.has_eta = true;
        c.eta_secs = max(1, ceil(rem_ms / 1000.0) as i64);
    }
    c
}

struct MatrixMetrics {
    cols: i64 = 1,
    rows: i64 = 1,
    step_x: f32 = 14.5,
    step_y: f32 = 14.5,
    height: f32 = 11.5,
}

fn compute_matrix_metrics(grid_w: f32, count: i64) -> MatrixMetrics {
    let w = max(CELL_SIDE, grid_w);
    let cols = max(1, floor(((w + CELL_GAP) / (CELL_SIDE + CELL_GAP)) as f64) as i64);
    let rows = if count <= 0 { 1 } else { (count + cols - 1) / cols };
    let step_x: f32 = if cols > 1 && count > cols {
        max(CELL_GAP, (w - cols * CELL_SIDE) / (cols - 1)) + CELL_SIDE
    } else {
        CELL_SIDE + CELL_GAP
    };
    let step_y: f32 = CELL_SIDE + CELL_GAP;
    let height: f32 = rows * CELL_SIDE + max(0, rows - 1) * CELL_GAP;
    MatrixMetrics {
        cols: cols,
        rows: rows,
        step_x: step_x,
        step_y: step_y,
        height: height,
    }
}

fn format_duration_ms(ms_in: i64) -> u8[..24] {
    let ms = max(0, ms_in);
    var out: u8[..24] = [];
    if ms < 1000 {
        format(out, ms, "ms");
    } else {
        let tenths = (ms + 50) / 100;
        let whole = tenths / 10;
        let frac = tenths % 10;
        format(out, whole, ".", frac, "s");
    }
    out
}

fn format_usd_2(v: f64) -> u8[..24] {
    let safe = if is_finite(v) && v > 0.0 { v } else { 0.0 };
    let cents = floor(safe * 100.0 + 0.5) as i64;
    let dollars = cents / 100;
    let rem = cents % 100;
    var out: u8[..24] = [];
    if rem < 10 {
        format(out, "$", dollars, ".0", rem);
    } else {
        format(out, "$", dollars, ".", rem);
    }
    out
}

fn format_usd_3(v: f64) -> u8[..24] {
    let safe = if is_finite(v) && v > 0.0 { v } else { 0.0 };
    let mills = floor(safe * 1000.0 + 0.5) as i64;
    let d0 = mills / 1000;
    let rem = mills % 1000;
    let d1 = rem / 100;
    let d2 = (rem / 10) % 10;
    let d3 = rem % 10;
    var out: u8[..24] = [];
    format(out, "$", d0, ".", d1, d2, d3);
    out
}

// --- Typed Events & Default 240-Lead Enrichment Batch ---

enum FanOutGridEvent {
    Select { has_task: bool, task: FanOutTask },
    Retry { ids: u8[..32][..128] },
    FilterChanged { has_status: bool, status: FanOutStatus },
}

fn domain_name(idx: i64) -> const u8[:] {
    let m = idx % 24;
    if m == 0 { return "linear.app"; }
    if m == 1 { return "stripe.com"; }
    if m == 2 { return "vercel.com"; }
    if m == 3 { return "supabase.com"; }
    if m == 4 { return "raycast.com"; }
    if m == 5 { return "figma.com"; }
    if m == 6 { return "retool.com"; }
    if m == 7 { return "notion.so"; }
    if m == 8 { return "intercom.com"; }
    if m == 9 { return "posthog.com"; }
    if m == 10 { return "planetscale.com"; }
    if m == 11 { return "resend.com"; }
    if m == 12 { return "clerk.com"; }
    if m == 13 { return "turso.tech"; }
    if m == 14 { return "neon.tech"; }
    if m == 15 { return "fly.io"; }
    if m == 16 { return "railway.app"; }
    if m == 17 { return "render.com"; }
    if m == 18 { return "workos.com"; }
    if m == 19 { return "sentry.io"; }
    if m == 20 { return "datadoghq.com"; }
    if m == 21 { return "loom.com"; }
    if m == 22 { return "attio.com"; }
    "ramp.com"
}

fn default_result_en(r_i: i64) -> const u8[:] {
    let m = r_i % 6;
    if m == 0 { return "Series B · 180 employees · DevTools · ICP score 94%"; }
    if m == 1 { return "Enterprise · 840 employees · FinTech · ICP score 91%"; }
    if m == 2 { return "Series A · 65 employees · Infra SaaS · ICP score 89%"; }
    if m == 3 { return "Series C · 410 employees · Collaboration · ICP score 87%"; }
    if m == 4 { return "Growth · 290 employees · Cloud Platform · ICP score 92%"; }
    "Seed+ · 42 employees · AI Tooling · ICP score 88%"
}

fn default_result_zh(r_i: i64) -> const u8[:] {
    let m = r_i % 6;
    if m == 0 { return "B 轮 · 180 人 · 开发者工具 · ICP 匹配度 94%"; }
    if m == 1 { return "企业级 · 840 人 · 金融科技 · ICP 匹配度 91%"; }
    if m == 2 { return "A 轮 · 65 人 · 基础设施 SaaS · ICP 匹配度 89%"; }
    if m == 3 { return "C 轮 · 410 人 · 协同办公 · ICP 匹配度 87%"; }
    if m == 4 { return "成长期 · 290 人 · 云平台 · ICP 匹配度 92%"; }
    "种子轮+ · 42 人 · AI 工具链 · ICP 匹配度 88%"
}

fn format_lead_id(idx: i64) -> u8[..32] {
    let d0 = (idx / 100) % 10;
    let d1 = (idx / 10) % 10;
    let d2 = idx % 10;
    var out: u8[..32] = [];
    format(out, "lead-", d0, d1, d2);
    out
}

fn format_worker_slot(idx: i64) -> u8[..24] {
    let w_num = (idx % 16) + 1;
    var out: u8[..24] = [];
    if w_num < 10 {
        format(out, "worker-0", w_num);
    } else {
        format(out, "worker-", w_num);
    }
    out
}

fn default_enrichment_tasks() -> FanOutTask[..320] {
    var out: FanOutTask[..320] = [];
    var idx: i64 = 0;
    while idx < 240 {
        let base = domain_name(idx);
        let cohort = idx / 24;
        var lbl: u8[..48] = [];
        if cohort == 0 {
            lbl.append(base);
        } else {
            format(lbl, base, " #", cohort);
        }
        let tid = format_lead_id(idx);
        let wk = format_worker_slot(idx);
        let dur_ms = 920 + ((idx * 173) % 1450);
        let start_ms = (idx / 16) * 1150 + ((idx % 7) * 90);

        if idx == 31 || idx == 58 || idx == 93 || idx == 119 || idx == 134 {
            out.push(
                task_new(tid, lbl)
                    .with_status(FanOutStatus.Failed)
                    .with_worker(wk)
                    .with_timing(start_ms, start_ms + dur_ms + 1800)
                    .with_attempts(3)
                    .with_cost(0.018)
                    .with_error("429 rate_limit_exceeded on enrichment upstream after 3 attempts")
                    .with_error_zh("上游富化接口连续 3 次返回 429 速率限制错误"),
            );
        } else if idx == 108 || idx == 127 || idx == 141 || idx == 149 || idx == 154 || idx == 161 {
            out.push(
                task_new(tid, lbl)
                    .with_status(FanOutStatus.Retrying)
                    .with_worker(wk)
                    .with_start_ms(17200)
                    .with_attempts(2)
                    .with_cost(0.014)
                    .with_error("WHOIS socket timeout — retrying with exponential backoff (1.6s)")
                    .with_error_zh("WHOIS 连接超时 — 正在指数退避重试 (1.6s)"),
            );
        } else if idx < 146 {
            let r_i = idx % 6;
            let att_c: i64 = if (idx % 19) == 0 { 2 } else { 1 };
            let cost_v: f64 = 0.012 + (idx % 5) * 0.002;
            out.push(
                task_new(tid, lbl)
                    .with_status(FanOutStatus.Done)
                    .with_worker(wk)
                    .with_timing(start_ms, start_ms + dur_ms)
                    .with_attempts(att_c)
                    .with_cost(cost_v)
                    .with_result(default_result_en(r_i))
                    .with_result_zh(default_result_zh(r_i)),
            );
        } else if idx < 168 {
            out.push(
                task_new(tid, lbl)
                    .with_status(FanOutStatus.Running)
                    .with_worker(wk)
                    .with_start_ms(17900 + (idx % 9) * 140)
                    .with_cost(0.006)
                    .with_result("Fetching LinkedIn headcount & Crunchbase funding signals…")
                    .with_result_zh("正在抓取团队规模与融资信号…"),
            );
        } else {
            out.push(task_new(tid, lbl).with_status(FanOutStatus.Queued));
        }
        idx += 1;
    }
    out
}

// --- Stateful Component Model & Public API (1:1 Rust Parity) ---

struct FanOutGrid {
    id_str: u8[..48] = [],
    title: u8[..64] = [],
    title_zh: u8[..64] = [],
    has_title_zh: bool = false,
    uses_default_title_zh: bool = true,
    job: u8[..80] = [],
    job_zh: u8[..80] = [],
    has_job_zh: bool = false,
    uses_default_job_zh: bool = true,
    has_icon: bool = false,
    icon: u8[..32] = [],
    tasks: FanOutTask[..320] = [],
    has_workers: bool = true,
    workers: i64 = 16,
    now_ms: i64 = 19400,
    has_hovered: bool = false,
    hovered_idx: i64 = -1,
    has_focused: bool = false,
    focused_idx: i64 = -1,
    has_pinned: bool = false,
    pinned_id: u8[..32] = [],
    has_filter: bool = false,
    active_filter: FanOutStatus = FanOutStatus.Done,
    tip_x: kui_ui::Slide = kui_ui::Slide {},
    tip_y: kui_ui::Slide = kui_ui::Slide {},
    tip_ready: bool = false,
    has_last_tip: bool = false,
    last_tip_idx: i64 = -1,
    last_mouse_x: f32 = -10000.0,
    last_mouse_y: f32 = -10000.0,
    measured_grid_w: f32 = 580.0,
    last_viewport_w: f32 = 0.0,
    started_at: f64 = -1.0,
    loading: bool = false,
    empty: bool = false,
    event_log: FanOutGridEvent[..16] = [],
}

fn find_task_idx_by_id(tasks_in: const FanOutTask[:], target: const u8[:]) -> i64 {
    if target.len == 0 { return -1; }
    var idx: i64 = 0;
    while idx < tasks_in.len {
        if bytes_eq(tasks_in[idx].id, target) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn copy_tasks_into(dst: FanOutTask[..320]&, src: const FanOutTask[:]) {
    dst.resize(0);
    var idx: i64 = 0;
    while idx < src.len && dst.len < MAX_TASKS {
        dst.push(src[idx]);
        idx += 1;
    }
}

fn push_event(g: FanOutGrid&, ev: FanOutGridEvent) {
    if g.event_log.len >= MAX_EVENTS {
        var idx: i64 = 0;
        while idx + 1 < g.event_log.len {
            g.event_log[idx] = g.event_log[idx + 1];
            idx += 1;
        }
        g.event_log.resize(g.event_log.len - 1);
    }
    g.event_log.push(ev);
}

fn events(g: const FanOutGrid&) -> const FanOutGridEvent[:] {
    g.event_log
}

fn drain_events(g: FanOutGrid&) -> FanOutGridEvent[..16] {
    var out: FanOutGridEvent[..16] = [];
    var idx: i64 = 0;
    while idx < g.event_log.len {
        out.push(g.event_log[idx]);
        idx += 1;
    }
    g.event_log.resize(0);
    out
}

// Create a `FanOutGrid` preloaded with the 240-lead enrichment fan-out batch (1:1 Rust `FanOutGrid::new`).
fn new(id: const u8[:] = "fan-out-grid") -> FanOutGrid {
    FanOutGrid {
        id_str: buf48(if id.len > 0 { id } else { "fan-out-grid" }),
        title: buf64("Fan-out"),
        title_zh: buf64("并发扇出"),
        has_title_zh: true,
        uses_default_title_zh: true,
        job: buf80("Enrich 240 leads"),
        job_zh: buf80("补全 240 条线索"),
        has_job_zh: true,
        uses_default_job_zh: true,
        has_icon: false,
        icon: [],
        tasks: default_enrichment_tasks(),
        has_workers: true,
        workers: 16,
        now_ms: 19400,
        has_hovered: false,
        hovered_idx: -1,
        has_focused: false,
        focused_idx: -1,
        has_pinned: false,
        pinned_id: [],
        has_filter: false,
        active_filter: FanOutStatus.Done,
        tip_x: kui_ui::slide_snappy(8.0),
        tip_y: kui_ui::slide_snappy(48.0),
        tip_ready: false,
        has_last_tip: false,
        last_tip_idx: -1,
        last_mouse_x: -10000.0,
        last_mouse_y: -10000.0,
        measured_grid_w: DEFAULT_PANEL_W - 2.0 * PANEL_PAD_X,
        last_viewport_w: 0.0,
        started_at: kui_ui::now_secs(),
        loading: false,
        empty: false,
        event_log: [],
    }
}

fn with_title(g: FanOutGrid, title: const u8[:]) -> FanOutGrid {
    var out = g;
    out.title = buf64(title);
    if out.uses_default_title_zh {
        out.title_zh.resize(0);
        out.has_title_zh = false;
    }
    out
}

fn with_title_zh(g: FanOutGrid, title_zh: const u8[:]) -> FanOutGrid {
    var out = g;
    out.title_zh = buf64(title_zh);
    out.has_title_zh = title_zh.len > 0;
    out.uses_default_title_zh = false;
    out
}

fn with_job(g: FanOutGrid, job: const u8[:]) -> FanOutGrid {
    var out = g;
    out.job = buf80(job);
    if out.uses_default_job_zh {
        out.job_zh.resize(0);
        out.has_job_zh = false;
    }
    out
}

fn with_job_zh(g: FanOutGrid, job_zh: const u8[:]) -> FanOutGrid {
    var out = g;
    out.job_zh = buf80(job_zh);
    out.has_job_zh = job_zh.len > 0;
    out.uses_default_job_zh = false;
    out
}

fn with_icon(g: FanOutGrid, icon: const u8[:]) -> FanOutGrid {
    var out = g;
    out.icon = buf32(icon);
    out.has_icon = icon.len > 0;
    out
}

fn with_tasks(g: FanOutGrid, tasks_in: const FanOutTask[:]) -> FanOutGrid {
    var out = g;
    copy_tasks_into(out.tasks, tasks_in);
    if out.has_pinned && find_task_idx_by_id(out.tasks, out.pinned_id) < 0 {
        out.has_pinned = false;
        out.pinned_id.resize(0);
    }
    if out.has_hovered && (out.hovered_idx < 0 || out.hovered_idx >= out.tasks.len) {
        out.has_hovered = false;
        out.hovered_idx = -1;
    }
    if out.has_focused && (out.focused_idx < 0 || out.focused_idx >= out.tasks.len) {
        out.has_focused = false;
        out.focused_idx = -1;
    }
    if out.has_last_tip && (out.last_tip_idx < 0 || out.last_tip_idx >= out.tasks.len) {
        out.has_last_tip = false;
        out.last_tip_idx = -1;
    }
    out
}

fn with_workers(g: FanOutGrid, workers: i64) -> FanOutGrid {
    var out = g;
    if workers <= 0 {
        out.has_workers = false;
        out.workers = 0;
    } else {
        out.has_workers = true;
        out.workers = max(1, workers);
    }
    out
}

fn with_now_ms(g: FanOutGrid, now_ms: i64) -> FanOutGrid {
    var out = g;
    out.now_ms = max(0, now_ms);
    out
}

fn with_selected_id(g: FanOutGrid, id: const u8[:]) -> FanOutGrid {
    var out = g;
    if id.len > 0 {
        out.has_pinned = true;
        out.pinned_id = buf32(id);
    } else {
        out.has_pinned = false;
        out.pinned_id.resize(0);
    }
    out
}

fn with_loading(g: FanOutGrid, loading: bool) -> FanOutGrid {
    var out = g;
    out.loading = loading;
    out
}

fn with_empty(g: FanOutGrid, empty: bool) -> FanOutGrid {
    var out = g;
    out.empty = empty;
    out
}

fn tasks(g: const FanOutGrid&) -> const FanOutTask[:] {
    g.tasks
}

fn set_tasks(g: FanOutGrid&, tasks_in: const FanOutTask[:]) {
    copy_tasks_into(g.tasks, tasks_in);
    if g.has_pinned && find_task_idx_by_id(g.tasks, g.pinned_id) < 0 {
        g.has_pinned = false;
        g.pinned_id.resize(0);
    }
    if g.has_hovered && (g.hovered_idx < 0 || g.hovered_idx >= g.tasks.len) {
        g.has_hovered = false;
        g.hovered_idx = -1;
    }
    if g.has_focused && (g.focused_idx < 0 || g.focused_idx >= g.tasks.len) {
        g.has_focused = false;
        g.focused_idx = -1;
    }
    if g.has_last_tip && (g.last_tip_idx < 0 || g.last_tip_idx >= g.tasks.len) {
        g.has_last_tip = false;
        g.last_tip_idx = -1;
    }
}

fn set_now_ms(g: FanOutGrid&, now_ms: i64) {
    g.now_ms = max(0, now_ms);
}

fn counts(g: const FanOutGrid&) -> FanOutCounts {
    let w = if g.has_workers { g.workers } else { 0 };
    compute_fan_out_counts(g.tasks, w, g.now_ms)
}

fn selected_task(g: const FanOutGrid&) -> FanOutTask, bool {
    if !g.has_pinned { return FanOutTask {}, false; }
    let idx = find_task_idx_by_id(g.tasks, g.pinned_id);
    if idx < 0 { return FanOutTask {}, false; }
    return g.tasks[idx], true;
}

fn select_task(g: FanOutGrid&, id: const u8[:]) {
    let idx = find_task_idx_by_id(g.tasks, id);
    if idx >= 0 {
        g.has_pinned = true;
        g.pinned_id = g.tasks[idx].id;
        push_event(g, FanOutGridEvent.Select {
            has_task: true,
            task: g.tasks[idx],
        });
    } else {
        g.has_pinned = false;
        g.pinned_id.resize(0);
        push_event(g, FanOutGridEvent.Select {
            has_task: false,
            task: FanOutTask {},
        });
    }
}

fn toggle_filter(g: FanOutGrid&, status: FanOutStatus) {
    if g.has_filter && g.active_filter == status {
        g.has_filter = false;
    } else {
        g.has_filter = true;
        g.active_filter = status;
    }
    push_event(g, FanOutGridEvent.FilterChanged {
        has_status: g.has_filter,
        status: g.active_filter,
    });
}

// Retry all failed tasks in place (`attempts + 1`, `status -> Running`, clears error/error_zh & end_ms,
// preserves result empty instead of inventing text) and emit `FanOutGridEvent.Retry`.
fn retry_failed(g: FanOutGrid&) -> u8[..32][..320] {
    var retried: u8[..32][..320] = [];
    var ev_ids: u8[..32][..128] = [];
    let now = g.now_ms;
    var idx: i64 = 0;
    while idx < g.tasks.len {
        if g.tasks[idx].status == FanOutStatus.Failed {
            g.tasks[idx].status = FanOutStatus.Running;
            g.tasks[idx].attempts = max(2, g.tasks[idx].attempts + 1);
            g.tasks[idx].has_start = true;
            g.tasks[idx].start_ms = now;
            g.tasks[idx].has_end = false;
            g.tasks[idx].end_ms = 0;
            g.tasks[idx].has_error = false;
            g.tasks[idx].error.resize(0);
            g.tasks[idx].has_error_zh = false;
            g.tasks[idx].error_zh.resize(0);
            retried.push(g.tasks[idx].id);
            if ev_ids.len < MAX_EVENT_RETRY_IDS {
                ev_ids.push(g.tasks[idx].id);
            }
        }
        idx += 1;
    }
    if g.has_filter && g.active_filter == FanOutStatus.Failed {
        g.has_filter = false;
    }
    if retried.len > 0 {
        push_event(g, FanOutGridEvent.Retry { ids: ev_ids });
    }
    retried
}

fn active_inspector_idx(g: const FanOutGrid&) -> i64 {
    if g.has_hovered && g.hovered_idx >= 0 && g.hovered_idx < g.tasks.len {
        return g.hovered_idx;
    }
    if g.has_pinned {
        let p_idx = find_task_idx_by_id(g.tasks, g.pinned_id);
        if p_idx >= 0 { return p_idx; }
    }
    if g.has_focused && g.focused_idx >= 0 && g.focused_idx < g.tasks.len {
        return g.focused_idx;
    }
    -1
}

// --- Pointer Coordinate Hit-Testing & Event Scanning (`libtcc -O2` safe) ---

struct PointerScan {
    has_move: bool = false,
    move_x: f32 = 0.0,
    move_y: f32 = 0.0,
    has_down: bool = false,
    down_x: f32 = 0.0,
    down_y: f32 = 0.0,
}

fn scan_pointer_events(evs: const kui_ui::UiEvent[:]) -> PointerScan {
    var out = PointerScan {};
    var idx: i64 = 0;
    while idx < evs.len {
        let ev = evs[idx];
        if ev.kind == kui_ui::UiEventKind.MouseMove {
            out.has_move = true;
            out.move_x = ev.x;
            out.move_y = ev.y;
        } else if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 && !ev.cancelled {
            out.has_down = true;
            out.down_x = ev.x;
            out.down_y = ev.y;
        }
        idx += 1;
    }
    out
}

fn point_in_bounds_pad(b: kui_ui::Bounds, px: f32, py: f32, tol: f32) -> bool {
    if b.size.width <= 0.5 || b.size.height <= 0.5 { return false; }
    px >= b.origin.x - tol
        && px <= b.origin.x + b.size.width + tol
        && py >= b.origin.y - tol
        && py <= b.origin.y + b.size.height + tol
}

// Map window-space `(mx, my)` directly onto exact `(row, col) -> cell_idx` inside the matrix bounds.
fn hit_test_matrix_cell(
    grid_bounds: kui_ui::Bounds,
    grid_w: f32,
    task_count: i64,
    mx: f32,
    my: f32,
) -> i64 {
    if task_count <= 0 || grid_bounds.size.width <= 1.0 || grid_bounds.size.height <= 1.0 {
        return -1;
    }
    let eff_w = max(CELL_SIDE, if grid_bounds.size.width > 24.0 { grid_bounds.size.width } else { grid_w });
    let m = compute_matrix_metrics(eff_w, task_count);
    let lx = mx - grid_bounds.origin.x;
    let ly = my - grid_bounds.origin.y;
    if lx < -2.0 || ly < -2.0 { return -1; }
    if lx > grid_bounds.size.width + 2.0 || ly > grid_bounds.size.height + 2.0 { return -1; }
    let col = floor((lx / m.step_x) as f64) as i64;
    let row = floor((ly / m.step_y) as f64) as i64;
    if col >= 0 && col < m.cols && row >= 0 && row < m.rows {
        let idx = row * m.cols + col;
        if idx >= 0 && idx < task_count {
            return idx;
        }
    }
    -1
}

// --- Shared Visual & Motion Sub-Builders ---

fn rolling_int_el(
    ui: kui_ui::Ui&,
    eid: u64,
    value: i64,
    size_px: f32,
    weight: kui_ui::FontWeight,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let whole: i64 = floor(max(0.0, shown) + 0.5) as i64;
    var buf: u8[..24] = [];
    format(buf, whole);
    kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .font_weight(weight)
        .text_color(color)
        .whitespace_nowrap()
}

fn rolling_usd2_el(
    ui: kui_ui::Ui&,
    eid: u64,
    value: f64,
    size_px: f32,
    weight: kui_ui::FontWeight,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let buf = format_usd_2(shown);
    kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .font_weight(weight)
        .text_color(color)
        .whitespace_nowrap()
}

fn fog_tactile(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    radius: f32,
    rest_bg: kgpui::Hsla,
    hover_bg: kgpui::Hsla,
    rest_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    is_toggled: bool,
    has_toggle_aria: bool,
    rm: bool,
    p: kui::ProPalette,
    content: kui_ui::El,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let face_bg = kui::pro_mix_color(rest_bg, hover_bg, hov);
    let face_bdr = kui::pro_mix_color(rest_border, hover_border, hov);
    let ix: f32 = if rm { 0.0 } else { min(1.8, 1.2 * down) };
    let iy: f32 = if rm { 0.0 } else { min(1.3, 0.8 * down) };
    let face_rad = max(2.0, radius - iy * 0.4);

    var wrap = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .relative()
        .rounded(radius)
        .cursor_pointer()
        .focus_ring(p.focus);

    if has_toggle_aria {
        wrap = wrap.checked(is_toggled);
    }

    if face_bg.a > 0.001 || face_bdr.a > 0.001 {
        var face = kui_ui::div(ui)
            .absolute()
            .top(iy)
            .left(ix)
            .right(ix)
            .bottom(iy)
            .rounded(face_rad)
            .bg(face_bg);
        if face_bdr.a > 0.001 {
            face = face.border_1().border_color(face_bdr);
        }
        wrap = wrap.child(face);
    }

    wrap.child(
        kui_ui::div(ui)
            .relative()
            .top(if rm { 0.0 } else { 0.5 * down })
            .child(content),
    )
}

// --- Matrix Canvas Renderer (`libtcc -O2` safe: dynamic slice + `while` loop) ---

fn paint_single_cell(
    dl: kui_ui::DrawList&,
    pb: kui_ui::PathBuilder&,
    p: kui::ProPalette,
    pin_ring: kgpui::Hsla,
    m: MatrixMetrics,
    idx: i64,
    status: FanOutStatus,
    is_active: bool,
    is_pinned: bool,
    dimmed: bool,
    elapsed_s: f32,
    rm: bool,
) {
    var enter: f32 = 1.0;
    if !rm {
        let delay = min((idx as f32) * 0.002, 0.42);
        enter = kui::pro_ease(kui_ui::clamp01((elapsed_s - delay) / 0.36));
    }
    if enter <= 0.01 { return; }

    let col = idx % m.cols;
    let row = idx / m.cols;
    let x: f32 = col * m.step_x;
    let y: f32 = row * m.step_y;

    let scale: f32 = if is_active { 1.30 } else { 0.60 + 0.40 * enter };
    var breathe: f32 = 1.0;
    if !rm && status == FanOutStatus.Retrying {
        let ph = (elapsed_s / 1.10 + idx * 0.13) * TAU;
        breathe = 0.58 + 0.42 * (0.5 + 0.5 * (sin(ph as f64) as f32));
    }
    let alpha: f32 = enter * breathe * (if dimmed { 0.18 } else { 1.0 });

    let side = CELL_SIDE * scale;
    let delta = (side - CELL_SIDE) * 0.5;
    let rx = x - delta;
    let ry = y - delta;
    let rad = 2.2 * min(scale, 1.15);
    let sc = status_colors(status, p);

    if is_pinned {
        pb.reset();
        pb.add_rounded_rect(rx - 2.0, ry - 2.0, side + 4.0, side + 4.0, 5.0, 5.0);
        pb.fill_into(dl, pin_ring.opacity(alpha));
    }

    pb.reset();
    pb.add_rounded_rect(rx, ry, side, side, rad, rad);
    pb.fill_into(dl, sc.bg.opacity(alpha));

    let stroke_c = if is_active || is_pinned {
        sc.ink.opacity(alpha)
    } else {
        sc.edge.opacity(alpha * 0.78)
    };
    pb.reset();
    pb.add_rounded_rect(rx, ry, side, side, rad, rad);
    pb.stroke_into(dl, 1.0, stroke_c, true);

    if !rm && status == FanOutStatus.Running && !dimmed {
        let sweep = frac_f32((elapsed_s + idx * 0.097) / 1.30);
        let band_w = max(3.0, side * 0.46);
        let band_x = -band_w + sweep * (side + band_w * 1.4);
        let cl_left = max(1.0, band_x);
        let cl_right = min(side - 1.0, band_x + band_w);
        if cl_right > cl_left + 0.5 {
            let shine_a: f32 = (if p.dark { 0.28 } else { 0.62 }) * alpha;
            pb.reset();
            pb.add_rounded_rect(
                rx + cl_left,
                ry + 1.0,
                cl_right - cl_left,
                max(1.0, side - 2.0),
                2.0,
                2.0,
            );
            pb.fill_into(dl, kgpui::hsla(0.0, 0.0, 1.0, shine_a));
        }
    }
}

fn build_matrix_canvas(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    tasks_in: const FanOutTask[:],
    grid_w: f32,
    m: MatrixMetrics,
    has_filter: bool,
    active_filter: FanOutStatus,
    active_idx: i64,
    pinned_idx: i64,
    elapsed_s: f32,
    rm: bool,
) -> kui_ui::El {
    let pin_ring = if p.dark {
        p.blue.opacity(0.45)
    } else {
        kgpui::hsla(215.0 / 360.0, 1.0, 0.44, 0.35)
    };

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    // Paint non-elevated cells first, then elevated pinned/active cell on top so 1.30x scale & pin ring stay crisp.
    var idx: i64 = 0;
    while idx < tasks_in.len {
        if idx != active_idx && idx != pinned_idx {
            let st = tasks_in[idx].status;
            let dimmed = has_filter && (st != active_filter);
            paint_single_cell(dl, pb, p, pin_ring, m, idx, st, false, false, dimmed, elapsed_s, rm);
        }
        idx += 1;
    }
    if pinned_idx >= 0 && pinned_idx < tasks_in.len && pinned_idx != active_idx {
        let st = tasks_in[pinned_idx].status;
        let dimmed = has_filter && (st != active_filter);
        paint_single_cell(dl, pb, p, pin_ring, m, pinned_idx, st, false, true, dimmed, elapsed_s, rm);
    }
    if active_idx >= 0 && active_idx < tasks_in.len {
        let st = tasks_in[active_idx].status;
        let dimmed = has_filter && (st != active_filter);
        let is_pin = pinned_idx == active_idx;
        paint_single_cell(dl, pb, p, pin_ring, m, active_idx, st, true, is_pin, dimmed, elapsed_s, rm);
    }

    kui_ui::canvas_el(ui, max(CELL_SIDE, grid_w), m.height, dl.vertices)
}

// --- Legend Filter Tray Builder (`libtcc -O2` safe: `while` loop) ---

fn build_legend_tray(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    counts: FanOutCounts,
    has_filter: bool,
    active_filter: FanOutStatus,
    rm: bool,
) -> kui_ui::El {
    let eid_legend = legend_eid(base);
    var legend = kui_ui::div(ui)
        .id_u64(eid_legend)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Show only status", "按状态筛选"))
        .relative()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(2.0);

    if has_filter {
        let sel_eid = filter_eid(base, active_filter);
        legend = legend.child(kui::pro_pill_indicator(
            ui,
            eid_legend,
            sel_eid,
            6.0,
            p.chip,
            p.line,
            false,
        ));
    }

    let statuses: FanOutStatus[4] = [
        FanOutStatus.Done,
        FanOutStatus.Running,
        FanOutStatus.Retrying,
        FanOutStatus.Failed,
    ];
    let cnts: i64[4] = [counts.done, counts.running, counts.retrying, counts.failed];

    var fi: i64 = 0;
    while fi < 4 {
        let st = statuses[fi];
        let cnt = cnts[fi];
        let pressed = has_filter && active_filter == st;
        if cnt > 0 || pressed {
            let sc = status_colors(st, p);
            let other_active = has_filter && !pressed;
            let dim_t = kui::pro_spring_f32(
                ui,
                filter_dim_eid(base, st),
                if other_active { 0.45 } else { 1.0 },
                0.20,
            );

            var cnt_buf: u8[..16] = [];
            format(cnt_buf, cnt);
            let word = status_legend_word(ui, st);
            var aria_buf: u8[..48] = [];
            format(aria_buf, cnt, " ", word);

            let inner = kui_ui::div(ui)
                .h(FOOT_H)
                .px_pad(6.0)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(
                    kui_ui::div(ui)
                        .size(8.0)
                        .flex_none()
                        .rounded(2.5)
                        .bg(sc.bg)
                        .border_1()
                        .border_color(sc.edge.opacity(0.55)),
                )
                .child(
                    kui_ui::text_el(ui, cnt_buf)
                        .text_size(12.0)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, word)
                        .text_size(12.0)
                        .text_color(if pressed { p.ink } else { p.muted })
                        .whitespace_nowrap(),
                );

            let btn = fog_tactile(
                ui,
                filter_eid(base, st),
                aria_buf,
                6.0,
                kgpui::transparent_black(),
                p.chip_hover,
                kgpui::transparent_black(),
                p.line,
                pressed,
                true,
                rm,
                p,
                inner,
            );
            legend = legend.child(kui_ui::div(ui).relative().opacity(dim_t).child(btn));
        }
        fi += 1;
    }
    legend
}

// --- Floating 252px Cell Inspector Popover (`.overlay()` + `pro_phase` + X/Y Slide) ---

fn build_tip_overlay(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    tk: const FanOutTask&,
    now_ms: i64,
    is_pinned: bool,
    tip_left_px: f32,
    tip_bottom_px: f32,
    tip_w: f32,
    show_tip: bool,
    pop_amt: f32,
) -> kui_ui::El {
    let zh = is_zh(ui);
    let tip_bg = if p.dark { kui_ui::rgb(0x232326) } else { p.card };
    let sc = status_colors(tk.status, p);
    let failed_sc = status_colors(FanOutStatus.Failed, p);

    var meta: u8[..128] = [];
    if tk.has_worker && tk.worker.len > 0 {
        meta.append(tk.worker);
    }
    if tk.has_start {
        let end_v = if tk.has_end { tk.end_ms } else { max(now_ms, tk.start_ms) };
        if end_v > tk.start_ms {
            if meta.len > 0 { meta.append(" · "); }
            let dur_s = format_duration_ms(end_v - tk.start_ms);
            meta.append(dur_s);
        }
    }
    if tk.attempts >= 2 {
        if meta.len > 0 { meta.append(" · "); }
        if zh {
            format(meta, "第 ", tk.attempts, " 次尝试");
        } else {
            format(meta, "attempt ", tk.attempts);
        }
    }
    if tk.has_cost && is_finite(tk.cost) {
        if meta.len > 0 { meta.append(" · "); }
        let cost_s = format_usd_3(tk.cost);
        meta.append(cost_s);
    }

    let lbl = display_label(tk, zh);
    let status_txt = status_label(ui, tk.status);
    let err_txt, has_err = display_error(tk, zh);
    let res_txt, has_res = display_result(tk, zh);

    let dy = 5.0 * (1.0 - pop_amt);
    let vis_op = if show_tip && pop_amt < 0.02 { 0.02 } else { pop_amt };

    var card = kui_ui::div(ui)
        .id_u64(tip_card_eid(base))
        .overlay()
        .absolute()
        .left(tip_left_px)
        .bottom(tip_bottom_px - dy)
        .w(tip_w)
        .px_pad(12.0)
        .pt(9.0)
        .pb(10.0)
        .rounded(10.0)
        .bg(tip_bg)
        .border_1()
        .border_color(if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.14) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.09) })
        .shadow_lg()
        .opacity(vis_op)
        .flex_col()
        .gap(4.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, lbl)
                                .text_size(13.0)
                                .font_medium()
                                .text_color(p.ink)
                                .truncate(),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .h(18.0)
                        .px_pad(6.0)
                        .flex_none()
                        .rounded(4.0)
                        .bg(sc.bg)
                        .flex_row()
                        .items_center()
                        .child(
                            kui_ui::text_el(ui, status_txt)
                                .text_size(11.0)
                                .font_medium()
                                .text_color(sc.ink)
                                .whitespace_nowrap(),
                        ),
                ),
        );

    if meta.len > 0 {
        card = card.child(
            kui_ui::text_el(ui, meta)
                .text_size(11.5)
                .text_color(p.muted),
        );
    }
    if has_err {
        card = card.child(
            kui_ui::text_el(ui, err_txt)
                .text_size(12.0)
                .line_height(17.0)
                .text_color(failed_sc.ink),
        );
    }
    if has_res {
        card = card.child(
            kui_ui::text_el(ui, res_txt)
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.text),
        );
    }
    if is_pinned {
        card = card.child(
            kui_ui::div(ui)
                .pt(2.0)
                .child(
                    kui_ui::text_el(
                        ui,
                        kui::tr(
                            ui,
                            "Pinned · click cell or Esc to release",
                            "已固定 · 点击单元格或按 Esc 取消",
                        ),
                    )
                        .text_size(10.5)
                        .text_color(kui::pro_mix_color(p.muted, p.blue, 0.45)),
                ),
        );
    }
    card
}

// --- Loading & Empty States (1:1 Rust Parity) ---

fn build_loading_view(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    panel_bg: kgpui::Hsla,
    panel_border: kgpui::Hsla,
    avail_w: f32,
    elapsed_s: f32,
    rm: bool,
) -> kui_ui::El {
    if !rm {
        ui.request_animation_frame();
    }
    let phase = if rm { 0.5 } else { frac_f32(elapsed_s / 1.4) };
    let card_w = min(DEFAULT_PANEL_W, max(120.0, avail_w));
    let bar_max = max(60.0, card_w - 34.0);
    let hdr_left = min(180.0, max(60.0, card_w * 0.46));
    let hdr_right = min(140.0, max(50.0, card_w * 0.36));

    let box_el = kui_ui::div(ui)
        .id_u64(loading_eid(base))
        .busy(true)
        .w_full()
        .max_w(DEFAULT_PANEL_W)
        .flex_col()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, hdr_left, 14.0, 4.0, phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, hdr_right, 14.0, 4.0, phase + 0.15)),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .p(16.0)
                .rounded(10.0)
                .bg(panel_bg)
                .border_1()
                .border_color(panel_border)
                .flex_col()
                .gap(8.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, min(420.0, bar_max), 12.0, 3.0, phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, min(460.0, bar_max), 12.0, 3.0, phase + 0.1))
                .child(kui::pro_skeleton_bar_shimmer(ui, min(390.0, bar_max), 12.0, 3.0, phase + 0.2))
                .child(kui::pro_skeleton_bar_shimmer(ui, min(240.0, bar_max), 12.0, 3.0, phase + 0.3)),
        );

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .flex_row()
        .justify_center()
        .child(box_el)
}

fn build_empty_view(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    panel_bg: kgpui::Hsla,
    panel_border: kgpui::Hsla,
    rm: bool,
) -> kui_ui::El {
    let cta_lbl = kui::tr(ui, "Load sample batch", "加载示例批次");
    let cta_inner = kui_ui::div(ui)
        .h(28.0)
        .px_pad(10.0)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, cta_lbl)
                .text_size(12.5)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap(),
        );
    let cta_btn = fog_tactile(
        ui,
        empty_load_eid(base),
        cta_lbl,
        7.0,
        p.card,
        p.chip_hover,
        p.line_strong,
        p.line_strong,
        false,
        false,
        rm,
        p,
        cta_inner,
    );

    let card = kui_ui::div(ui)
        .id_u64(empty_eid(base))
        .w_full()
        .max_w(DEFAULT_PANEL_W)
        .rounded(10.0)
        .bg(panel_bg)
        .border_1()
        .border_color(panel_border)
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
                .child(kui::pro_icon(ui, kui::ProIcon.Grid, 18.0, p.muted)),
        )
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "No fan-out tasks queued", "暂无并发扇出任务"))
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink),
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
                            "Dispatch a batch job to watch parallel worker cells complete in real time.",
                            "派发批处理任务后，即可在此实时观察各工作节点完成进度。",
                        ),
                    )
                        .text_size(13.0)
                        .line_height(19.0)
                        .text_color(p.muted)
                        .text_center(),
                ),
        )
        .child(kui_ui::div(ui).pt(4.0).child(cta_btn));

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .flex_row()
        .justify_center()
        .child(card)
}

// --- Main Render Pipeline (1:1 Rust Parity) ---

fn render(g: FanOutGrid&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = is_zh(ui);
    let now = kui_ui::now_secs();
    if g.started_at < 0.0 {
        g.started_at = now;
    }
    let elapsed_s: f32 = max(0.0, (now - g.started_at) as f32);

    let base = root_eid(g.id_str);
    let eid_panel = panel_eid(base);
    let eid_grid = grid_eid(base);
    let eid_retry = retry_btn_eid(base);
    let eid_retry_pres = retry_pres_eid(base);
    let eid_empty_load = empty_load_eid(base);
    let eid_tip_pop = tip_pop_eid(base);
    let eid_tip_card = tip_card_eid(base);

    let panel_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { p.panel };
    let panel_border = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.10)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.06)
    };
    let mark_accent = if p.dark {
        p.blue
    } else {
        kgpui::hsla(215.0 / 360.0, 1.0, 0.44, 0.765)
    };

    // Measure responsive available grid width (zero horizontal overflow on narrow mobile & desktop)
    let same_vp = g.last_viewport_w > 0.5 && abs(g.last_viewport_w - ui.viewport_w) < 0.5;
    g.last_viewport_w = ui.viewport_w;
    let measured_root_w = ui.bounds_of(base).size.width;
    let measured_panel_w = ui.bounds_of(eid_panel).size.width;
    let avail_outer_w = if same_vp && measured_root_w > 40.0 {
        min(measured_root_w, ui.viewport_w)
    } else {
        ui.viewport_w
    };
    let target_panel_w = if same_vp && measured_panel_w > 40.0 {
        min(DEFAULT_PANEL_W, min(measured_panel_w, avail_outer_w))
    } else {
        min(DEFAULT_PANEL_W, max(120.0, avail_outer_w))
    };
    let cur_grid_w = max(CELL_SIDE, target_panel_w - 2.0 * PANEL_PAD_X - 2.0);
    if abs(cur_grid_w - g.measured_grid_w) > 1.5 {
        g.measured_grid_w = cur_grid_w;
        ui.request_animation_frame();
    }

    // 1. Handle empty-state CTA click before empty return
    if (g.empty || g.tasks.len == 0) && ui.was_clicked(eid_empty_load) {
        g.empty = false;
        if g.tasks.len == 0 {
            g.tasks = default_enrichment_tasks();
        }
        g.started_at = now;
    }

    // 2. Loading skeleton state
    if g.loading {
        return build_loading_view(ui, p, base, panel_bg, panel_border, avail_outer_w, elapsed_s, rm);
    }

    // 3. Empty state
    if g.empty || g.tasks.len == 0 {
        return build_empty_view(ui, p, base, panel_bg, panel_border, rm);
    }

    // 4. Process interactive legend filter clicks, Retry button click, real pointer hit-testing, and 2D keyboard navigation
    if ui.was_clicked(filter_eid(base, FanOutStatus.Done)) {
        toggle_filter(g, FanOutStatus.Done);
    }
    if ui.was_clicked(filter_eid(base, FanOutStatus.Running)) {
        toggle_filter(g, FanOutStatus.Running);
    }
    if ui.was_clicked(filter_eid(base, FanOutStatus.Retrying)) {
        toggle_filter(g, FanOutStatus.Retrying);
    }
    if ui.was_clicked(filter_eid(base, FanOutStatus.Failed)) {
        toggle_filter(g, FanOutStatus.Failed);
    }
    if ui.was_clicked(eid_retry) {
        let _ = retry_failed(g);
    }

    let grid_bounds = ui.bounds_of(eid_grid);
    let pscan = scan_pointer_events(ui.events);
    let on_grid_surface = ui.is_hovered(eid_grid) || ui.is_hovered(eid_tip_card);
    let mouse_moved = pscan.has_move
        || abs(ui.mouse_pos.x - g.last_mouse_x) > 0.25
        || abs(ui.mouse_pos.y - g.last_mouse_y) > 0.25;
    g.last_mouse_x = ui.mouse_pos.x;
    g.last_mouse_y = ui.mouse_pos.y;

    // Real pointer coordinate hover hit-test (matches GPUI `on_hover` + `on_mouse_move`)
    if !on_grid_surface {
        if g.has_hovered {
            g.has_hovered = false;
            g.hovered_idx = -1;
        }
    } else if mouse_moved {
        if point_in_bounds_pad(grid_bounds, ui.mouse_pos.x, ui.mouse_pos.y, 2.0) {
            let hit = hit_test_matrix_cell(grid_bounds, cur_grid_w, g.tasks.len, ui.mouse_pos.x, ui.mouse_pos.y);
            if hit >= 0 {
                g.has_hovered = true;
                g.hovered_idx = hit;
            } else {
                g.has_hovered = false;
                g.hovered_idx = -1;
            }
        } else {
            g.has_hovered = false;
            g.hovered_idx = -1;
        }
    }

    // Real pointer coordinate MouseDown click-to-pin on exact `(row, col)` cell
    let grid_pressed_or_hit = ui.is_hovered(eid_grid)
        || ui.is_pressed(eid_grid)
        || ui.was_clicked(eid_grid)
        || ui.is_hovered(eid_tip_card)
        || ui.is_pressed(eid_tip_card)
        || ui.was_clicked(eid_tip_card);
    if pscan.has_down
        && grid_pressed_or_hit
        && point_in_bounds_pad(grid_bounds, pscan.down_x, pscan.down_y, 2.0)
    {
        let hit = hit_test_matrix_cell(grid_bounds, cur_grid_w, g.tasks.len, pscan.down_x, pscan.down_y);
        if hit >= 0 && hit < g.tasks.len {
            if g.has_pinned && bytes_eq(g.pinned_id, g.tasks[hit].id) {
                g.has_pinned = false;
                g.pinned_id.resize(0);
                g.has_focused = false;
                g.focused_idx = -1;
                push_event(g, FanOutGridEvent.Select {
                    has_task: false,
                    task: FanOutTask {},
                });
            } else {
                g.has_focused = true;
                g.focused_idx = hit;
                g.has_pinned = true;
                g.pinned_id = g.tasks[hit].id;
                push_event(g, FanOutGridEvent.Select {
                    has_task: true,
                    task: g.tasks[hit],
                });
            }
            ui.set_focus(eid_grid, false);
        }
    }

    // 2D Keyboard Grid Navigation (`Left`, `Right`, `Up`, `Down`, `Home`, `End`, `Return`/`Space`, `Escape`)
    let grid_focused = ui.is_focused(eid_grid) || ui.is_focused(base);
    let key_esc = ui.key_pressed_named("Escape") || ui.key_pressed_named("escape");
    if key_esc && (grid_focused || ui.focused_eid == 0) {
        g.has_focused = false;
        g.focused_idx = -1;
        g.has_hovered = false;
        g.hovered_idx = -1;
        if g.has_pinned {
            g.has_pinned = false;
            g.pinned_id.resize(0);
            push_event(g, FanOutGridEvent.Select {
                has_task: false,
                task: FanOutTask {},
            });
        }
    } else if grid_focused && g.tasks.len > 0 {
        let nav_metrics = compute_matrix_metrics(cur_grid_w, g.tasks.len);
        let cols = nav_metrics.cols;
        let last_idx = g.tasks.len - 1;
        var cur: i64 = 0;
        if g.has_focused && g.focused_idx >= 0 && g.focused_idx < g.tasks.len {
            cur = g.focused_idx;
        } else if g.has_pinned {
            let p_idx = find_task_idx_by_id(g.tasks, g.pinned_id);
            if p_idx >= 0 { cur = p_idx; }
        }

        let key_left = ui.key_pressed_named("Left")
            || ui.key_pressed_named("ArrowLeft")
            || ui.key_pressed_named("left")
            || ui.key_pressed_named("arrowleft");
        let key_right = ui.key_pressed_named("Right")
            || ui.key_pressed_named("ArrowRight")
            || ui.key_pressed_named("right")
            || ui.key_pressed_named("arrowright");
        let key_up = ui.key_pressed_named("Up")
            || ui.key_pressed_named("ArrowUp")
            || ui.key_pressed_named("up")
            || ui.key_pressed_named("arrowup");
        let key_down = ui.key_pressed_named("Down")
            || ui.key_pressed_named("ArrowDown")
            || ui.key_pressed_named("down")
            || ui.key_pressed_named("arrowdown");
        let key_home = ui.key_pressed_named("Home") || ui.key_pressed_named("home");
        let key_end = ui.key_pressed_named("End") || ui.key_pressed_named("end");
        let key_activate = ui.key_pressed_named("Return")
            || ui.key_pressed_named("Enter")
            || ui.key_pressed_named("Space")
            || ui.key_pressed_named(" ")
            || ui.key_pressed_named("enter")
            || ui.key_pressed_named("space");

        if key_left {
            g.has_focused = true;
            g.focused_idx = max(0, cur - 1);
        } else if key_right {
            g.has_focused = true;
            g.focused_idx = min(last_idx, cur + 1);
        } else if key_up {
            g.has_focused = true;
            g.focused_idx = max(0, cur - cols);
        } else if key_down {
            g.has_focused = true;
            g.focused_idx = min(last_idx, cur + cols);
        } else if key_home {
            g.has_focused = true;
            g.focused_idx = 0;
        } else if key_end {
            g.has_focused = true;
            g.focused_idx = last_idx;
        } else if key_activate {
            g.has_focused = true;
            g.focused_idx = cur;
            let tk = g.tasks[cur];
            if g.has_pinned && bytes_eq(g.pinned_id, tk.id) {
                g.has_pinned = false;
                g.pinned_id.resize(0);
                push_event(g, FanOutGridEvent.Select {
                    has_task: false,
                    task: FanOutTask {},
                });
            } else {
                g.has_pinned = true;
                g.pinned_id = tk.id;
                push_event(g, FanOutGridEvent.Select {
                    has_task: true,
                    task: tk,
                });
            }
        }
    }

    // 5. Compute dynamic counts & request animation frames while entering/running/retrying
    let c = counts(g);
    let has_live_anim = !rm && (c.running > 0 || c.retrying > 0 || elapsed_s < 0.90);
    if has_live_anim {
        ui.request_animation_frame();
    }

    // 6. Header (`flex_wrap()`, proportional telemetry, `pro_rolling_value`)
    let lead_mark = if g.has_icon {
        kui::pro_app_tile(ui, g.icon, 16.0)
    } else {
        kui_ui::svg_el(ui, FAN_OUT_MARK_SVG, 16.0, 16.0, mark_accent)
    };
    let title_txt: const u8[:] = if zh && g.has_title_zh { g.title_zh } else { g.title };
    let job_txt: const u8[:] = if zh && g.has_job_zh { g.job_zh } else { g.job };

    let done_sc = status_colors(FanOutStatus.Done, p);
    var eta_buf: u8[..40] = [];
    var eta_col = p.muted;
    if c.has_finished {
        eta_col = done_sc.ink;
        format(eta_buf, kui::tr(ui, "Done", "已完成"), " · ", c.finished_secs, "s");
    } else if c.has_eta {
        if zh {
            format(eta_buf, "剩余约 ", c.eta_secs, "s");
        } else {
            format(eta_buf, "~", c.eta_secs, "s left");
        }
    } else {
        eta_buf.append(kui::tr(ui, "Estimating…", "估算中…"));
    }

    var tot_buf: u8[..24] = [];
    format(tot_buf, " / ", c.total);

    let header = kui_ui::div(ui)
        .w_full()
        .mb(8.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(8.0)
                .child(lead_mark)
                .child(
                    kui_ui::text_el(ui, title_txt)
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.strong)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, job_txt)
                        .text_size(13.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(14.0)
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .items_center()
                        .gap(2.0)
                        .child(rolling_int_el(ui, done_num_eid(base), c.done, 12.0, kui_ui::FontWeight.Medium, p.ink))
                        .child(
                            kui_ui::text_el(ui, tot_buf)
                                .text_size(12.0)
                                .text_color(p.muted)
                                .whitespace_nowrap(),
                        ),
                )
                .child(rolling_usd2_el(ui, cost_num_eid(base), c.total_cost, 12.0, kui_ui::FontWeight.Medium, p.ink))
                .child(
                    kui_ui::text_el(ui, eta_buf)
                        .text_size(12.0)
                        .text_color(eta_col)
                        .whitespace_nowrap(),
                ),
        );

    // 7. Dynamic Matrix Canvas & Focusable Group Surface
    let metrics = compute_matrix_metrics(cur_grid_w, g.tasks.len);
    let active_idx = active_inspector_idx(g);
    let pinned_idx = if g.has_pinned { find_task_idx_by_id(g.tasks, g.pinned_id) } else { -1 };

    let matrix_canvas = build_matrix_canvas(
        ui,
        p,
        g.tasks,
        cur_grid_w,
        metrics,
        g.has_filter,
        g.active_filter,
        active_idx,
        pinned_idx,
        elapsed_s,
        rm,
    );

    let grid_el = kui_ui::div(ui)
        .id_u64(eid_grid)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(
            ui,
            "Fan-out worker task matrix — arrow keys inspect, Enter pins details",
            "并发扇出任务矩阵 — 方向键查看详情，回车固定任务卡片",
        ))
        .tab_index(0)
        .w_full()
        .h(metrics.height)
        .rounded(6.0)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(matrix_canvas);

    // 8. Legend Filter Tray (`pro_pill_indicator` + `pro_spring_f32`) & `pro_phase` Retry Button
    let legend = build_legend_tray(ui, p, base, c, g.has_filter, g.active_filter, rm);

    let failed_sc = status_colors(FanOutStatus.Failed, p);
    let retry_amt = kui::pro_phase(ui, eid_retry_pres, c.failed > 0, 0.20, 0.16);
    var shown_failed = c.failed;
    {
        let rst .= ui.state_of(eid_retry_pres);
        if c.failed > 0 {
            rst.int_val = c.failed;
        } else if rst.int_val > 0 {
            shown_failed = rst.int_val;
        }
    }

    var footer = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(legend);

    if c.failed > 0 || retry_amt > 0.005 {
        var retry_lbl: u8[..40] = [];
        if zh {
            format(retry_lbl, "重试 ", max(1, shown_failed), " 个失败项");
        } else {
            format(retry_lbl, "Retry ", max(1, shown_failed), " failed");
        }
        let retry_inner = kui_ui::div(ui)
            .h(FOOT_H)
            .px_pad(7.0)
            .flex_row()
            .items_center()
            .gap(5.0)
            .child(kui::pro_icon(ui, kui::ProIcon.Refresh, 13.0, failed_sc.ink))
            .child(
                kui_ui::text_el(ui, retry_lbl)
                    .text_size(12.0)
                    .font_medium()
                    .text_color(failed_sc.ink)
                    .whitespace_nowrap(),
            );
        let retry_btn = fog_tactile(
            ui,
            eid_retry,
            retry_lbl,
            6.0,
            kgpui::transparent_black(),
            failed_sc.bg,
            kgpui::transparent_black(),
            failed_sc.edge,
            false,
            false,
            rm,
            p,
            retry_inner,
        );
        footer = footer.child(kui_ui::div(ui).opacity(retry_amt).child(retry_btn));
    }

    // 9. Floating `252px` Cell Inspector Popover with Smooth X/Y `Slide::snappy` Glide
    let base_panel_h = PANEL_PAD_TOP + metrics.height + PANEL_GAP + FOOT_H + PANEL_PAD_BOTTOM;
    let measured_panel_h = ui.bounds_of(eid_panel).size.height;
    let eff_panel_h = if same_vp && measured_panel_h > base_panel_h {
        measured_panel_h
    } else {
        base_panel_h
    };
    let panel_w = cur_grid_w + 2.0 * PANEL_PAD_X;
    let tip_w = min(TIP_W, max(180.0, panel_w - 16.0));

    if active_idx >= 0 && active_idx < g.tasks.len {
        g.has_last_tip = true;
        g.last_tip_idx = active_idx;
        let col = active_idx % metrics.cols;
        let row = active_idx / metrics.cols;
        let cell_cx = PANEL_PAD_X + col * metrics.step_x + CELL_SIDE * 0.5;
        let cell_top = PANEL_PAD_TOP + row * metrics.step_y;
        let target_left = kui_ui::clampf(cell_cx - tip_w * 0.5, 8.0, max(8.0, panel_w - tip_w - 8.0));
        let target_bottom = eff_panel_h - cell_top + 8.0;
        if rm || !g.tip_ready {
            g.tip_x.reset(target_left);
            g.tip_y.reset(target_bottom);
            g.tip_ready = true;
        } else {
            g.tip_x.duration(target_left, 0.18, false);
            g.tip_y.duration(target_bottom, 0.18, false);
        }
    } else {
        g.tip_ready = false;
    }

    let tip_left_px, tip_x_moving = g.tip_x.value(rm);
    let tip_bottom_px, tip_y_moving = g.tip_y.value(rm);
    if tip_x_moving || tip_y_moving {
        ui.request_animation_frame();
    }

    let show_tip = active_idx >= 0 && active_idx < g.tasks.len;
    let display_idx = if show_tip {
        active_idx
    } else if g.has_last_tip && g.last_tip_idx >= 0 && g.last_tip_idx < g.tasks.len {
        g.last_tip_idx
    } else {
        -1
    };
    let pop_amt = kui::pro_phase(ui, eid_tip_pop, show_tip && display_idx >= 0, 0.20, 0.15);

    var panel = kui_ui::div(ui)
        .id_u64(eid_panel)
        .relative()
        .w_full()
        .px_pad(PANEL_PAD_X)
        .pt(PANEL_PAD_TOP)
        .pb(PANEL_PAD_BOTTOM)
        .rounded(10.0)
        .bg(panel_bg)
        .border_1()
        .border_color(panel_border)
        .shadow(fog_card_shadow(p.dark))
        .flex_col()
        .gap(PANEL_GAP)
        .child(grid_el)
        .child(footer);

    if (show_tip || pop_amt > 0.005) && display_idx >= 0 && display_idx < g.tasks.len {
        let is_pin = pinned_idx == display_idx;
        let tip_el = build_tip_overlay(
            ui,
            p,
            base,
            g.tasks[display_idx],
            g.now_ms,
            is_pin,
            tip_left_px,
            tip_bottom_px,
            tip_w,
            show_tip,
            pop_amt,
        );
        panel = panel.child(tip_el);
    }

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(DEFAULT_PANEL_W)
                .flex_col()
                .child(header)
                .child(panel),
        )
}

// Legacy argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, g: FanOutGrid&) -> kui_ui::El {
    render(g, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: FanOutGrid[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("fan-out-grid"); }
    buf48(str("fan-out-grid-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(FanOutGrid {}); }
    let grid .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        grid = new(sid);
    }
    grid.render(ui)
}
