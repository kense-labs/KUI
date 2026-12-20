// TraceWaterfall — Live hierarchical execution trace waterfall across orchestrators,
// sub-agents, LLM calls, and tools with shared millisecond timeline, automatic round axis ticks,
// live "now" cursor, per-span token/cost readouts, inline SLOWEST bottleneck badge,
// collapsible branches embedding child mini-marks inside parent bars, and expandable span inspector.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, ARIA, and interaction pure-K port of upstream KUI:
//   - registry/src/components/trace_waterfall.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs ("trace-waterfall")

namespace kui_trace_waterfall;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.draw;
import engine.path;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.brand_mark;
import primitives.pro_icons;
import components.pro_chrome;

// --- Constants & Capacity Limits ---

const MAX_SPANS: i64 = 24;
const MAX_DESCENDANTS: i64 = 23;
const MAX_FOLDED_MARKS: i64 = 24;
const MAX_COLLAPSED: i64 = 24;
const MAX_EVENTS: i64 = 32;

const DEFAULT_WIDTH: f32 = 806.0;
const STACK_BP: f32 = 560.0;
const HIDE_DETAIL_BP: f32 = 360.0;
const TAU_F32: f32 = 6.28318530718;
const FRAC_PI_2_F32: f32 = 1.57079632679;

let SPARK_SVG: const u8[:] = "<path d=\"M7 1.2c.4 2.9 1.9 4.4 4.8 4.8-2.9.4-4.4 1.9-4.8 4.8C6.6 7.9 5.1 6.4 2.2 6 5.1 5.6 6.6 4.1 7 1.2Z\" fill=\"currentColor\"></path><circle cx=\"11.6\" cy=\"11.4\" r=\"1.1\" fill=\"currentColor\" opacity=\"0.55\"></circle>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:trace_waterfall:slot0",  "demo:trace_waterfall:slot1",
    "demo:trace_waterfall:slot2",  "demo:trace_waterfall:slot3",
    "demo:trace_waterfall:slot4",  "demo:trace_waterfall:slot5",
    "demo:trace_waterfall:slot6",  "demo:trace_waterfall:slot7",
    "demo:trace_waterfall:slot8",  "demo:trace_waterfall:slot9",
    "demo:trace_waterfall:slot10", "demo:trace_waterfall:slot11",
    "demo:trace_waterfall:slot12", "demo:trace_waterfall:slot13",
    "demo:trace_waterfall:slot14", "demo:trace_waterfall:slot15",
];

// --- ElementId Helpers (matching `pro_eid(&self.id, ...)` in trace_waterfall.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn eid_pair(base: u64, prefix: const u8[:], key: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_child(base, prefix), key)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "trace-waterfall" })
}

fn mode_switch_eid(base: u64) -> u64 { eid_key(base, "trace-mode-switch") }
fn mode_cost_eid(base: u64) -> u64 { eid_key(base, "trace-mode-cost") }
fn mode_tokens_eid(base: u64) -> u64 { eid_key(base, "trace-mode-tokens") }
fn status_pill_eid(base: u64) -> u64 { eid_key(base, "trace-status") }
fn status_chk_eid(base: u64) -> u64 { eid_key(base, "tw-done-chk") }
fn status_lbl_eid(base: u64) -> u64 { eid_key(base, "tw-status-lbl") }
fn tick_layer_eid(base: u64) -> u64 { eid_key(base, "trace-tick-layer") }
fn now_frac_eid(base: u64) -> u64 { eid_key(base, "trace-now-frac") }
fn any_hov_eid(base: u64) -> u64 { eid_key(base, "tw-any-hov") }

fn stat_roll_eid(base: u64, idx: i64) -> u64 {
    kui_ui::eid_index(eid_key(base, "tstat-roll"), idx)
}

fn trow_eid(base: u64, span_id: const u8[:]) -> u64 { eid_pair(base, "trow", span_id) }
fn tchev_eid(base: u64, span_id: const u8[:]) -> u64 { eid_pair(base, "tchev", span_id) }
fn hov_eid(base: u64, span_id: const u8[:]) -> u64 { eid_pair(base, "tw-hov", span_id) }
fn ts_eid(base: u64, span_id: const u8[:]) -> u64 { eid_pair(base, "ts", span_id) }
fn td_eid(base: u64, span_id: const u8[:]) -> u64 { eid_pair(base, "td", span_id) }
fn tbranch_eid(base: u64, span_id: const u8[:]) -> u64 { eid_pair(base, "tbranch", span_id) }
fn tbranch_phase_eid(base: u64, span_id: const u8[:]) -> u64 { eid_pair(base, "tbranch-p", span_id) }
fn tfold_eid(base: u64, span_id: const u8[:]) -> u64 { eid_pair(base, "tfold", span_id) }
fn tfold_phase_eid(base: u64, span_id: const u8[:]) -> u64 { eid_pair(base, "tfold-p", span_id) }
fn tpop_eid(base: u64, span_id: const u8[:]) -> u64 { eid_pair(base, "tpop", span_id) }
fn insp_close_eid(base: u64, span_id: const u8[:]) -> u64 { eid_pair(base, "insp-close", span_id) }
fn insp_chk_eid(base: u64, span_id: const u8[:]) -> u64 { eid_pair(base, "insp-chk", span_id) }

// --- UTF-8 Safe Bounded Buffers, Strings, Shadow & Key Helpers ---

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

fn buf160(src: const u8[:]) -> u8[..160] {
    var out: u8[..160] = [];
    let n = utf8_clip(src, 160);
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

fn bytes_lt(lhs: const u8[:], rhs: const u8[:]) -> bool {
    let lim = min(lhs.len, rhs.len);
    var idx: i64 = 0;
    while idx < lim {
        if lhs[idx] != rhs[idx] { return lhs[idx] < rhs[idx]; }
        idx += 1;
    }
    lhs.len < rhs.len
}

fn eq_ci(lhs: const u8[:], rhs: const u8[:]) -> bool {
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
    while i <= hay.len - needle.len {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            var a = hay[i + j];
            var b = needle[j];
            if a >= 'A' && a <= 'Z' { a += 32; }
            if b >= 'A' && b <= 'Z' { b += 32; }
            if a != b {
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

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn tr_zh(zh: bool, en: const u8[:], zh_s: const u8[:]) -> const u8[:] {
    if zh { zh_s } else { en }
}

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

// Dual-layer card elevation shadow matching `pro_card_shadow(p.dark)` in `pro_chrome.rs`.
fn tw_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn key_is_up(kn: const u8[:]) -> bool {
    kn == "Up" || kn == "ArrowUp" || kn == "up" || kn == "arrowup"
}

fn key_is_down(kn: const u8[:]) -> bool {
    kn == "Down" || kn == "ArrowDown" || kn == "down" || kn == "arrowdown"
}

fn key_is_left(kn: const u8[:]) -> bool {
    kn == "Left" || kn == "ArrowLeft" || kn == "left" || kn == "arrowleft"
}

fn key_is_right(kn: const u8[:]) -> bool {
    kn == "Right" || kn == "ArrowRight" || kn == "right" || kn == "arrowright"
}

fn key_is_home(kn: const u8[:]) -> bool {
    kn == "Home" || kn == "home"
}

fn key_is_end(kn: const u8[:]) -> bool {
    kn == "End" || kn == "end"
}

fn key_is_activate(kn: const u8[:]) -> bool {
    kn == "Return" || kn == "Enter" || kn == "Space" || kn == " "
        || kn == "return" || kn == "enter" || kn == "space"
}

fn key_is_escape(kn: const u8[:]) -> bool {
    kn == "Escape" || kn == "escape"
}

// --- Formatting Helpers (1:1 Rust `trace_waterfall.rs` L409-455) ---

fn nice_time_axis_ms(max_ms: i64, min_range_ms: i64) -> i64 {
    let target = max(max(max_ms, min_range_ms), 1000);
    let thresh = (target * 1.04) as i64;
    let steps: i64[14] = [
        2000, 4000, 5000, 8000, 10000, 12000, 15000, 20000,
        30000, 45000, 60000, 90000, 120000, 300000,
    ];
    var idx: i64 = 0;
    while idx < 14 {
        if steps[idx] >= thresh {
            return steps[idx];
        }
        idx += 1;
    }
    ((target + 29999) / 30000) * 30000
}

fn append_padded_digits(out: u8[..48]&, frac: i64, width: i64) {
    var divs: i64[5] = [1, 10, 100, 1000, 10000];
    var pos: i64 = width - 1;
    while pos >= 0 {
        let d = (frac / divs[pos]) % 10;
        out.push('0' + (d as u8));
        pos -= 1;
    }
}

fn format_fixed_f64(
    val_in: f64,
    decimals: i64,
    prefix: const u8[:],
    suffix: const u8[:],
) -> u8[..48] {
    var out: u8[..48] = [];
    if prefix.len > 0 { out.append(prefix); }
    let v = if is_finite(val_in) { val_in } else { 0.0 };
    let neg = v < 0.0;
    let mag = if neg { -v } else { v };
    let dec = clamp(decimals, 0, 4);
    var scale: f64 = 1.0;
    var scale_i: i64 = 1;
    var di: i64 = 0;
    while di < dec {
        scale *= 10.0;
        scale_i *= 10;
        di += 1;
    }
    let scaled = floor(mag * scale + 0.5) as i64;
    if neg && scaled > 0 { out.push('-'); }
    let whole = scaled / scale_i;
    let frac = scaled % scale_i;
    format(out, whole);
    if dec > 0 {
        out.push('.');
        append_padded_digits(out, frac, dec);
    }
    if suffix.len > 0 { out.append(suffix); }
    out
}

fn fmt_ms(ms_in: i64) -> u8[..24] {
    var out: u8[..24] = [];
    let ms = max(0, ms_in);
    if ms < 1000 {
        format(out, ms, "ms");
        return out;
    }
    if ms < 60000 {
        let secs_f: f64 = ms / 1000.0;
        let tenths = floor(secs_f * 10.0 + 0.5) as i64;
        let whole = tenths / 10;
        let frac = tenths % 10;
        format(out, whole, ".", frac, "s");
        return out;
    }
    let mins = ms / 60000;
    let rem_s = (ms % 60000) / 1000;
    format(out, mins, "m ");
    if rem_s < 10 { out.push('0'); }
    format(out, rem_s, "s");
    out
}

fn format_span_ms(ms_in: i64) -> u8[..24] {
    fmt_ms(ms_in)
}

fn format_span_usd(cost_in: f64) -> u8[..24] {
    var out: u8[..24] = [];
    if !is_finite(cost_in) || abs(cost_in) < 0.000001 {
        out.append("$0");
        return out;
    }
    let neg = cost_in < 0.0;
    let c = if neg { -cost_in } else { cost_in };
    if neg { out.push('-'); }
    out.push('$');
    if c < 0.01 {
        let scaled = floor(c * 10000.0 + 0.5) as i64;
        let whole = scaled / 10000;
        let rem = scaled % 10000;
        format(out, whole);
        out.push('.');
        out.push('0' + (((rem / 1000) % 10) as u8));
        out.push('0' + (((rem / 100) % 10) as u8));
        out.push('0' + (((rem / 10) % 10) as u8));
        out.push('0' + ((rem % 10) as u8));
        return out;
    }
    if c < 1.0 {
        let scaled = floor(c * 1000.0 + 0.5) as i64;
        let whole = scaled / 1000;
        let rem = scaled % 1000;
        let d1 = (rem / 100) % 10;
        let d2 = (rem / 10) % 10;
        let d3 = rem % 10;
        format(out, whole);
        if rem > 0 {
            out.push('.');
            out.push('0' + (d1 as u8));
            if d2 > 0 || d3 > 0 {
                out.push('0' + (d2 as u8));
            }
            if d3 > 0 {
                out.push('0' + (d3 as u8));
            }
        }
        return out;
    }
    let scaled = floor(c * 100.0 + 0.5) as i64;
    let whole = scaled / 100;
    let rem = scaled % 100;
    format(out, whole);
    out.push('.');
    out.push('0' + (((rem / 10) % 10) as u8));
    out.push('0' + ((rem % 10) as u8));
    out
}

// Backwards-compatible milli-cent helper (`mc = dollars * 10000`, e.g. 20 -> "$0.0020").
fn fmt_usd_mc(mc: i64) -> u8[..24] {
    format_span_usd(mc / 10000.0)
}

fn format_span_tokens(n_in: i64) -> u8[..24] {
    var out: u8[..24] = [];
    let n = max(0, n_in);
    if n < 1000 {
        format(out, n);
        return out;
    }
    if n < 100000 {
        let k_f: f64 = n / 1000.0;
        let tenths = floor(k_f * 10.0 + 0.5) as i64;
        let whole = tenths / 10;
        let frac = tenths % 10;
        format(out, whole);
        if frac > 0 {
            format(out, ".", frac);
        }
        out.push('k');
        return out;
    }
    let rounded_k = (n + 500) / 1000;
    format(out, rounded_k, "k");
    out
}

fn fmt_tick_ms(t_ms: i64) -> u8[..24] {
    var out: u8[..24] = [];
    if t_ms <= 0 {
        out.append("0s");
        return out;
    }
    if (t_ms % 1000) == 0 {
        format(out, t_ms / 1000, "s");
        return out;
    }
    let s_f: f64 = t_ms / 1000.0;
    let tenths = floor(s_f * 10.0 + 0.5) as i64;
    format(out, tenths / 10, ".", tenths % 10, "s");
    out
}

fn fmt_span_tag(dur_ms: i64, cost: f64, tot_tok: i64, show_tokens: bool) -> u8[..48] {
    var out: u8[..48] = [];
    let d = format_span_ms(dur_ms);
    out.append(d);
    if show_tokens {
        if tot_tok > 0 {
            out.append(" · ");
            let tk = format_span_tokens(tot_tok);
            out.append(tk);
            out.append(" tok");
        }
    } else if cost > 0.000001 {
        out.append(" · ");
        let usd = format_span_usd(cost);
        out.append(usd);
    }
    out
}

fn fmt_plus_n(n: i64) -> u8[..16] {
    var out: u8[..16] = [];
    format(out, "+", max(0, n));
    out
}

fn fmt_range(start_ms: i64, end_ms: i64) -> u8[..48] {
    var out: u8[..48] = [];
    let a = format_span_ms(start_ms);
    let b = format_span_ms(end_ms);
    out.append(a);
    out.append(" -> ");
    out.append(b);
    out
}

fn fmt_tok_detail(t_in: i64, t_out: i64) -> u8[..64] {
    var out: u8[..64] = [];
    let tot = t_in + t_out;
    if tot <= 0 {
        out.append("–");
        return out;
    }
    let a = format_span_tokens(tot);
    let bi = format_span_tokens(t_in);
    let bo = format_span_tokens(t_out);
    out.append(a);
    out.append(" (");
    out.append(bi);
    out.append(" in / ");
    out.append(bo);
    out.append(" out)");
    out
}

fn fmt_inspector_subtitle(
    kind_lbl: const u8[:],
    has_model: bool,
    model_str: const u8[:],
    range_str: const u8[:],
) -> u8[..160] {
    var out: u8[..160] = [];
    let n1 = utf8_clip(kind_lbl, 40);
    if n1 > 0 { out.append(kind_lbl[0..n1]); }
    if has_model && model_str.len > 0 {
        out.append(" · ");
        let n2 = utf8_clip(model_str, 48);
        if n2 > 0 { out.append(model_str[0..n2]); }
    }
    out.append(" · ");
    let rem = 160 - out.len;
    let n3 = utf8_clip(range_str, rem);
    if n3 > 0 { out.append(range_str[0..n3]); }
    out
}

fn fmt_row_aria(
    name: const u8[:],
    kind_lbl: const u8[:],
    status_lbl: const u8[:],
    dur_ms: i64,
) -> u8[..160] {
    var out: u8[..160] = [];
    let n1 = utf8_clip(name, 72);
    if n1 > 0 { out.append(name[0..n1]); }
    out.append(", ");
    let n2 = utf8_clip(kind_lbl, 28);
    if n2 > 0 { out.append(kind_lbl[0..n2]); }
    out.append(", ");
    let n3 = utf8_clip(status_lbl, 20);
    if n3 > 0 { out.append(status_lbl[0..n3]); }
    out.append(", ");
    let ds = format_span_ms(dur_ms);
    let rem = 160 - out.len;
    let n4 = utf8_clip(ds, rem);
    if n4 > 0 { out.append(ds[0..n4]); }
    out
}

// --- Public Data Model, Builders & Events (1:1 Rust Parity) ---

// Category of a `TraceSpan` determining bar tint and inspector metadata.
enum TraceSpanKind {
    Agent,
    SubAgent,
    Llm,
    Tool,
}

fn span_kind_label(kind: TraceSpanKind, zh: bool) -> const u8[:] {
    match kind {
        Agent => tr_zh(zh, "Agent run", "主智能体"),
        SubAgent => tr_zh(zh, "Sub-agent", "子智能体"),
        Llm => tr_zh(zh, "LLM call", "模型调用"),
        Tool => tr_zh(zh, "Tool call", "工具调用"),
    }
}

// Execution state of a `TraceSpan`.
enum TraceSpanStatus {
    Running,
    Done,
    Failed,
}

fn span_status_label(status: TraceSpanStatus, zh: bool) -> const u8[:] {
    match status {
        Running => tr_zh(zh, "Running", "运行中"),
        Done => tr_zh(zh, "Done", "已完成"),
        Failed => tr_zh(zh, "Failed", "失败"),
    }
}

// Flat arena record stored inside `TraceSpan.descendants` and `TraceWaterfall.spans`.
struct TraceSpanRecord {
    id: u8[..48] = [],
    name: u8[..80] = [],
    kind: TraceSpanKind = TraceSpanKind.Llm,
    status: TraceSpanStatus = TraceSpanStatus.Done,
    start_ms: i64 = 0,
    has_end_ms: bool = false,
    end_ms: i64 = 0,
    has_model: bool = false,
    model: u8[..48] = [],
    has_detail: bool = false,
    detail: u8[..64] = [],
    has_icon: bool = false,
    icon: u8[..24] = [],
    tokens_in: i64 = 0,
    tokens_out: i64 = 0,
    cost: f64 = 0.0,
    has_input: bool = false,
    input: u8[..160] = [],
    has_output: bool = false,
    output: u8[..160] = [],
    has_error: bool = false,
    error: u8[..160] = [],
    parent_idx: i64 = -1,
}

// Hierarchical execution span in `TraceWaterfall` (supports arbitrary depth & dynamic trees).
struct TraceSpan {
    id: u8[..48] = [],
    name: u8[..80] = [],
    kind: TraceSpanKind = TraceSpanKind.Llm,
    status: TraceSpanStatus = TraceSpanStatus.Done,
    start_ms: i64 = 0,
    has_end_ms: bool = false,
    end_ms: i64 = 0,
    has_model: bool = false,
    model: u8[..48] = [],
    has_detail: bool = false,
    detail: u8[..64] = [],
    has_icon: bool = false,
    icon: u8[..24] = [],
    tokens_in: i64 = 0,
    tokens_out: i64 = 0,
    cost: f64 = 0.0,
    has_input: bool = false,
    input: u8[..160] = [],
    has_output: bool = false,
    output: u8[..160] = [],
    has_error: bool = false,
    error: u8[..160] = [],
    descendants: TraceSpanRecord[..23] = [],
}

fn trace_span_new(
    id: const u8[:],
    name: const u8[:],
    kind: TraceSpanKind,
    start_ms: i64,
) -> TraceSpan {
    TraceSpan {
        id: buf48(id),
        name: buf80(name),
        kind: kind,
        status: TraceSpanStatus.Done,
        start_ms: max(0, start_ms),
        has_end_ms: false,
        end_ms: 0,
        has_model: false,
        model: [],
        has_detail: false,
        detail: [],
        has_icon: false,
        icon: [],
        tokens_in: 0,
        tokens_out: 0,
        cost: 0.0,
        has_input: false,
        input: [],
        has_output: false,
        output: [],
        has_error: false,
        error: [],
        descendants: [],
    }
}

fn span_new(
    id: const u8[:],
    name: const u8[:],
    kind: TraceSpanKind,
    start_ms: i64,
) -> TraceSpan {
    trace_span_new(id, name, kind, start_ms)
}

fn new(
    id: const u8[:],
    name: const u8[:],
    kind: TraceSpanKind,
    start_ms: i64,
) -> TraceSpan {
    trace_span_new(id, name, kind, start_ms)
}

fn with_status(span: TraceSpan, status: TraceSpanStatus) -> TraceSpan {
    var out = span;
    out.status = status;
    out
}

fn with_end_ms(span: TraceSpan, end_ms: i64) -> TraceSpan {
    var out = span;
    out.has_end_ms = true;
    out.end_ms = max(0, end_ms);
    out
}

fn with_model(span: TraceSpan, model: const u8[:]) -> TraceSpan {
    var out = span;
    out.has_model = model.len > 0;
    out.model = buf48(model);
    out
}

fn with_detail(span: TraceSpan, detail: const u8[:]) -> TraceSpan {
    var out = span;
    out.has_detail = detail.len > 0;
    out.detail = buf64(detail);
    out
}

fn with_icon(span: TraceSpan, icon: const u8[:]) -> TraceSpan {
    var out = span;
    out.has_icon = icon.len > 0;
    out.icon = buf24(icon);
    out
}

fn with_tokens(span: TraceSpan, tokens_in: i64, tokens_out: i64) -> TraceSpan {
    var out = span;
    out.tokens_in = max(0, tokens_in);
    out.tokens_out = max(0, tokens_out);
    out
}

fn with_cost(span: TraceSpan, cost: f64) -> TraceSpan {
    var out = span;
    out.cost = cost;
    out
}

fn with_io(span: TraceSpan, input: const u8[:], output: const u8[:]) -> TraceSpan {
    var out = span;
    out.has_input = input.len > 0;
    out.input = buf160(input);
    out.has_output = output.len > 0;
    out.output = buf160(output);
    out
}

fn with_input(span: TraceSpan, input: const u8[:]) -> TraceSpan {
    var out = span;
    out.has_input = input.len > 0;
    out.input = buf160(input);
    out
}

fn with_output(span: TraceSpan, output: const u8[:]) -> TraceSpan {
    var out = span;
    out.has_output = output.len > 0;
    out.output = buf160(output);
    out
}

fn with_error(span: TraceSpan, err_msg: const u8[:]) -> TraceSpan {
    var out = span;
    out.status = TraceSpanStatus.Failed;
    out.has_error = err_msg.len > 0;
    out.error = buf160(err_msg);
    out
}

fn span_to_record(span: const TraceSpan&, parent_idx: i64) -> TraceSpanRecord {
    TraceSpanRecord {
        id: span.id,
        name: span.name,
        kind: span.kind,
        status: span.status,
        start_ms: span.start_ms,
        has_end_ms: span.has_end_ms,
        end_ms: span.end_ms,
        has_model: span.has_model,
        model: span.model,
        has_detail: span.has_detail,
        detail: span.detail,
        has_icon: span.has_icon,
        icon: span.icon,
        tokens_in: span.tokens_in,
        tokens_out: span.tokens_out,
        cost: span.cost,
        has_input: span.has_input,
        input: span.input,
        has_output: span.has_output,
        output: span.output,
        has_error: span.has_error,
        error: span.error,
        parent_idx: parent_idx,
    }
}

fn append_span_child_into(out: TraceSpan&, kid: const TraceSpan&) {
    if out.descendants.len >= MAX_DESCENDANTS { return; }
    let kid_slot = out.descendants.len;
    let first_len = kid_slot + 1;
    out.descendants.resize(first_len, TraceSpanRecord {});
    out.descendants[kid_slot] = span_to_record(kid, -1);
    var di: i64 = 0;
    while di < kid.descendants.len && out.descendants.len < MAX_DESCENDANTS {
        var dn = kid.descendants[di];
        dn.parent_idx = if dn.parent_idx < 0 { kid_slot } else { kid_slot + 1 + dn.parent_idx };
        let next_len = out.descendants.len + 1;
        out.descendants.resize(next_len, TraceSpanRecord {});
        out.descendants[next_len - 1] = dn;
        di += 1;
    }
}

fn with_child(span: TraceSpan, kid: TraceSpan) -> TraceSpan {
    var out = span;
    append_span_child_into(out, kid);
    out
}

fn with_children(span: TraceSpan, kids: const TraceSpan[:]) -> TraceSpan {
    var out = span;
    out.descendants.resize(0);
    var ki: i64 = 0;
    while ki < kids.len {
        let kid = kids[ki];
        append_span_child_into(out, kid);
        ki += 1;
    }
    out
}

fn unpack_trace_tree(root: const TraceSpan&) -> TraceSpanRecord[..24] {
    var out: TraceSpanRecord[..24] = [];
    out.resize(1, TraceSpanRecord {});
    out[0] = span_to_record(root, -1);
    var di: i64 = 0;
    while di < root.descendants.len && out.len < MAX_SPANS {
        var dn = root.descendants[di];
        dn.parent_idx = if dn.parent_idx < 0 { 0 } else { dn.parent_idx + 1 };
        let next_len = out.len + 1;
        out.resize(next_len, TraceSpanRecord {});
        out[next_len - 1] = dn;
        di += 1;
    }
    out
}

// Strongly typed events emitted by `TraceWaterfall`.
enum TraceWaterfallEvent {
    OpenChanged { has_open: bool, open_id: u8[..48] },
    CollapsedChanged { ids: u8[..48][..24] },
}

// --- Summary & Folded Child Marks Engine (1:1 Rust L224-663) ---

struct FoldedMark {
    start_ms: i64 = 0,
    dur_ms: i64 = 0,
    kind: TraceSpanKind = TraceSpanKind.Tool,
    failed: bool = false,
}

struct FlatSpanRow {
    id: u8[..48] = [],
    has_parent: bool = false,
    parent_idx: i64 = -1,
    parent_id: u8[..48] = [],
    name: u8[..80] = [],
    kind: TraceSpanKind = TraceSpanKind.Llm,
    status: TraceSpanStatus = TraceSpanStatus.Done,
    has_detail: bool = false,
    detail: u8[..64] = [],
    has_model: bool = false,
    model: u8[..48] = [],
    has_artwork: bool = false,
    artwork_key: u8[..24] = [],
    level: i64 = 0,
    has_children: bool = false,
    descendant_calls: i64 = 0,
    folded: bool = false,
    visible: bool = true,
    start_ms: i64 = 0,
    end_ms: i64 = 0,
    duration_ms: i64 = 0,
    tokens_in: i64 = 0,
    tokens_out: i64 = 0,
    cost: f64 = 0.0,
    folded_marks: FoldedMark[..24] = [],
    has_input: bool = false,
    input: u8[..160] = [],
    has_output: bool = false,
    output: u8[..160] = [],
    has_error: bool = false,
    error: u8[..160] = [],
}

struct TraceSummary {
    rows: FlatSpanRow[..24] = [],
    total_duration_ms: i64 = 0,
    total_cost: f64 = 0.0,
    total_tokens: i64 = 0,
    llm_calls: i64 = 0,
    tool_calls: i64 = 0,
    error_count: i64 = 0,
    has_slowest: bool = false,
    slowest_id: u8[..48] = [],
    axis_range_ms: i64 = 12000,
    run_status: TraceSpanStatus = TraceSpanStatus.Done,
}

fn infer_span_artwork_direct(sp: const TraceSpanRecord&) -> u8[..24] {
    if sp.has_icon && sp.icon.len > 0 {
        return sp.icon;
    }
    if sp.has_model && sp.model.len > 0 {
        if contains_ci(sp.model, "claude") || contains_ci(sp.model, "opus") || contains_ci(sp.model, "sonnet") {
            return buf24("claude");
        }
        if contains_ci(sp.model, "gemini") {
            return buf24("gemini");
        }
        if contains_ci(sp.model, "gpt") || contains_ci(sp.model, "o1") || contains_ci(sp.model, "o3") || contains_ci(sp.model, "openai") {
            return buf24("openai");
        }
    }
    if contains_ci(sp.name, "stripe") || (sp.has_detail && eq_ci(sp.detail, "stripe")) {
        return buf24("stripe");
    }
    if contains_ci(sp.name, "github") || (sp.has_detail && eq_ci(sp.detail, "github")) {
        return buf24("github");
    }
    if contains_ci(sp.name, "slack") || (sp.has_detail && eq_ci(sp.detail, "slack")) {
        return buf24("slack");
    }
    if contains_ci(sp.name, "notion") || (sp.has_detail && eq_ci(sp.detail, "notion")) {
        return buf24("notion");
    }
    []
}

fn infer_span_artwork(spans: const TraceSpanRecord[:], idx: i64) -> u8[..24] {
    let direct = infer_span_artwork_direct(spans[idx]);
    if direct.len > 0 { return direct; }
    let kind = spans[idx].kind;
    if kind == TraceSpanKind.Agent || kind == TraceSpanKind.SubAgent {
        var ci: i64 = idx + 1;
        while ci < spans.len {
            if spans[ci].parent_idx == idx && spans[ci].kind == TraceSpanKind.Llm {
                let child_art = infer_span_artwork_direct(spans[ci]);
                if child_art.len > 0 { return child_art; }
            }
            ci += 1;
        }
    }
    []
}

fn infer_trace_tool_icon(name: const u8[:], has_detail: bool, detail: const u8[:]) -> kui::ProIcon {
    if contains_ci(name, "db")
        || contains_ci(name, "sql")
        || contains_ci(name, "postgres")
        || contains_ci(name, "usage")
        || (has_detail && (contains_ci(detail, "postgres") || contains_ci(detail, "sql")))
    {
        return kui::ProIcon.Database;
    }
    if contains_ci(name, "search") || contains_ci(name, "find") || contains_ci(name, "query") {
        return kui::ProIcon.Search;
    }
    if contains_ci(name, "fetch")
        || contains_ci(name, "http")
        || contains_ci(name, "web")
        || contains_ci(name, "url")
        || contains_ci(name, "review")
        || contains_ci(name, "page")
    {
        return kui::ProIcon.Globe;
    }
    if contains_ci(name, "verify")
        || contains_ci(name, "check")
        || contains_ci(name, "valid")
        || contains_ci(name, "cit")
    {
        return kui::ProIcon.Check;
    }
    if contains_ci(name, "read") || contains_ci(name, "file") || contains_ci(name, "doc") {
        return kui::ProIcon.PageDoc;
    }
    if contains_ci(name, "hook") || contains_ci(name, "link") {
        return kui::ProIcon.Link;
    }
    kui::ProIcon.Terminal
}

fn collapsed_list_contains(collapsed: const u8[..48][:], target: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < collapsed.len {
        if bytes_eq(collapsed[idx], target) { return true; }
        idx += 1;
    }
    false
}

fn compute_trace_summary_records(
    spans: const TraceSpanRecord[:],
    now_ms: i64,
    min_range_ms: i64,
    mark_slowest: bool,
    collapsed: const u8[..48][:],
) -> TraceSummary {
    var out = TraceSummary {};
    let n = min(spans.len, MAX_SPANS);
    if n <= 0 {
        out.axis_range_ms = nice_time_axis_ms(0, min_range_ms);
        return out;
    }

    out.rows.resize(n, FlatSpanRow {});
    var anc_hidden: bool[..24] = [];
    anc_hidden.resize(n, false);

    var llm_calls: i64 = 0;
    var tool_calls: i64 = 0;
    var error_count: i64 = 0;
    var has_running = false;

    // Pass 1 (pre-order forward): initialize row metadata, tree depth, visibility & counts.
    var i: i64 = 0;
    while i < n {
        let sp = spans[i];
        if sp.kind == TraceSpanKind.Llm { llm_calls += 1; }
        else if sp.kind == TraceSpanKind.Tool { tool_calls += 1; }

        if sp.status == TraceSpanStatus.Running { has_running = true; }
        else if sp.status == TraceSpanStatus.Failed { error_count += 1; }

        let p_idx = sp.parent_idx;
        let has_p = p_idx >= 0 && p_idx < i;
        let level: i64 = if has_p { out.rows[p_idx].level + 1 } else { 0 };
        let hidden = if has_p { anc_hidden[p_idx] || out.rows[p_idx].folded } else { false };
        anc_hidden[i] = hidden;
        if has_p {
            out.rows[p_idx].has_children = true;
        }

        let is_fold = collapsed_list_contains(collapsed, sp.id);
        let has_det = (sp.has_detail && sp.detail.len > 0) || (sp.has_model && sp.model.len > 0);
        let det_buf = if sp.has_detail && sp.detail.len > 0 {
            sp.detail
        } else if sp.has_model && sp.model.len > 0 {
            buf64(sp.model)
        } else {
            []
        };
        let art = infer_span_artwork(spans, i);
        let safe_cost = if is_finite(sp.cost) { sp.cost } else { 0.0 };
        let init_end = max(if sp.has_end_ms { sp.end_ms } else { now_ms }, sp.start_ms);

        var row = FlatSpanRow {
            id: sp.id,
            has_parent: has_p,
            parent_idx: if has_p { p_idx } else { -1 },
            parent_id: if has_p { out.rows[p_idx].id } else { [] },
            name: sp.name,
            kind: sp.kind,
            status: sp.status,
            has_detail: has_det,
            detail: det_buf,
            has_model: sp.has_model && sp.model.len > 0,
            model: sp.model,
            has_artwork: art.len > 0,
            artwork_key: art,
            level: level,
            has_children: false,
            descendant_calls: 0,
            folded: is_fold,
            visible: !hidden,
            start_ms: sp.start_ms,
            end_ms: init_end,
            duration_ms: 0,
            tokens_in: sp.tokens_in,
            tokens_out: sp.tokens_out,
            cost: safe_cost,
            folded_marks: [],
            has_input: sp.has_input && sp.input.len > 0,
            input: sp.input,
            has_output: sp.has_output && sp.output.len > 0,
            output: sp.output,
            has_error: sp.has_error && sp.error.len > 0,
            error: sp.error,
        };
        out.rows[i] = row;
        i += 1;
    }

    // Pass 2 (post-order reverse): roll up child tokens, cost, end_ms, descendant calls & folded mini-marks.
    var rev: i64 = n - 1;
    while rev >= 0 {
        let sp = spans[rev];
        var sum_in = sp.tokens_in;
        var sum_out = sp.tokens_out;
        var sum_cost = if is_finite(sp.cost) { sp.cost } else { 0.0 };
        var max_child_end: i64 = if sp.has_end_ms {
            sp.end_ms
        } else if sp.status == TraceSpanStatus.Running {
            max(now_ms, sp.start_ms)
        } else {
            sp.start_ms
        };
        var desc_calls: i64 = 0;
        var marks: FoldedMark[..24] = [];

        var ci: i64 = rev + 1;
        while ci < n {
            if spans[ci].parent_idx == rev {
                let child_r = out.rows[ci];
                sum_in += child_r.tokens_in;
                sum_out += child_r.tokens_out;
                sum_cost += child_r.cost;
                if child_r.end_ms > max_child_end {
                    max_child_end = child_r.end_ms;
                }
                desc_calls += child_r.descendant_calls + 1;
                if !child_r.has_children {
                    if marks.len < MAX_FOLDED_MARKS {
                        let next_m = marks.len + 1;
                        marks.resize(next_m, FoldedMark {});
                        marks[next_m - 1] = FoldedMark {
                            start_ms: child_r.start_ms,
                            dur_ms: max(0, child_r.end_ms - child_r.start_ms),
                            kind: child_r.kind,
                            failed: child_r.status == TraceSpanStatus.Failed,
                        };
                    }
                } else {
                    var mi: i64 = 0;
                    while mi < child_r.folded_marks.len && marks.len < MAX_FOLDED_MARKS {
                        let next_m = marks.len + 1;
                        marks.resize(next_m, FoldedMark {});
                        marks[next_m - 1] = child_r.folded_marks[mi];
                        mi += 1;
                    }
                }
            }
            ci += 1;
        }

        let resolved_end: i64 = if sp.has_end_ms {
            max(sp.end_ms, sp.start_ms)
        } else if sp.status == TraceSpanStatus.Running {
            max(now_ms, max(max_child_end, sp.start_ms))
        } else {
            max(max_child_end, sp.start_ms)
        };
        let dur = max(0, resolved_end - sp.start_ms);

        out.rows[rev].end_ms = resolved_end;
        out.rows[rev].duration_ms = dur;
        out.rows[rev].tokens_in = sum_in;
        out.rows[rev].tokens_out = sum_out;
        out.rows[rev].cost = sum_cost;
        out.rows[rev].descendant_calls = desc_calls;
        out.rows[rev].folded_marks = marks;

        rev -= 1;
    }

    // Pass 3: max_end & slowest finished LLM/Tool call.
    var max_end: i64 = 0;
    var has_slow = false;
    var best_dur: i64 = 0;
    var slow_id: u8[..48] = [];
    var si: i64 = 0;
    while si < n {
        let rr = out.rows[si];
        if rr.end_ms > max_end { max_end = rr.end_ms; }
        if rr.status == TraceSpanStatus.Done
            && (rr.kind == TraceSpanKind.Llm || rr.kind == TraceSpanKind.Tool)
            && rr.duration_ms > 0
            && (!has_slow || rr.duration_ms > best_dur)
        {
            has_slow = true;
            best_dur = rr.duration_ms;
            slow_id = rr.id;
        }
        si += 1;
    }

    let root_end = out.rows[0].end_ms;
    let effective_end = if has_running { max(max_end, now_ms) } else { max(max_end, root_end) };
    let root_st = spans[0].status;
    let run_status = if root_st == TraceSpanStatus.Failed {
        TraceSpanStatus.Failed
    } else if has_running || root_st == TraceSpanStatus.Running {
        TraceSpanStatus.Running
    } else if error_count > 0 {
        TraceSpanStatus.Done
    } else {
        root_st
    };

    out.total_duration_ms = max(0, effective_end - spans[0].start_ms);
    out.total_cost = out.rows[0].cost;
    out.total_tokens = out.rows[0].tokens_in + out.rows[0].tokens_out;
    out.llm_calls = llm_calls;
    out.tool_calls = tool_calls;
    out.error_count = error_count;
    out.has_slowest = mark_slowest && has_slow;
    out.slowest_id = if mark_slowest && has_slow { slow_id } else { [] };
    out.axis_range_ms = nice_time_axis_ms(effective_end, min_range_ms);
    out.run_status = run_status;
    out
}

fn compute_trace_summary(
    root: const TraceSpan&,
    now_ms: i64,
    min_range_ms: i64,
    mark_slowest: bool,
    collapsed_ids: const (const u8[:])[:],
) -> TraceSummary {
    let spans = unpack_trace_tree(root);
    var col_bufs: u8[..48][..24] = [];
    var ci: i64 = 0;
    while ci < collapsed_ids.len && col_bufs.len < MAX_COLLAPSED {
        let next_len = col_bufs.len + 1;
        col_bufs.resize(next_len, []);
        col_bufs[next_len - 1] = buf48(collapsed_ids[ci]);
        ci += 1;
    }
    compute_trace_summary_records(spans, now_ms, min_range_ms, mark_slowest, col_bufs)
}

// --- Default Pricing Launch Trace (1:1 Rust L665-807) ---

fn default_trace_root(zh: bool = false) -> TraceSpan {
    let plan = trace_span_new(
        "plan",
        tr_zh(zh, "Plan launch sequence", "规划上线序列"),
        TraceSpanKind.Llm,
        250,
    )
    .with_end_ms(2950)
    .with_model("Claude Opus 4.6")
    .with_tokens(3240, 880)
    .with_cost(0.052)
    .with_io(
        "Break the pricing launch into parallel copy review and Stripe price verification.",
        "1. Competitor & copy sub-agent\n2. Stripe sandbox webhook check\n3. Final checkout validation",
    );

    let search = trace_span_new("search", "web_search", TraceSpanKind.Tool, 3200)
        .with_end_ms(4500)
        .with_detail("Linear & Vercel pricing")
        .with_tokens(420, 1180)
        .with_cost(0.009)
        .with_io(
            "{ \"query\": \"B2B developer tool pricing tiers 2026\" }",
            "8 benchmark pricing pages parsed",
        );

    let read_copy = trace_span_new("read_copy", "read_file", TraceSpanKind.Tool, 4550)
        .with_end_ms(5150)
        .with_detail("pricing/tiers.mdx")
        .with_tokens(310, 620)
        .with_cost(0.003)
        .with_io(
            "{ \"path\": \"website/pricing/tiers.mdx\" }",
            "Loaded current 3-tier MDX table (142 lines)",
        );

    let draft_copy = trace_span_new(
        "draft_copy",
        tr_zh(zh, "Draft tier comparison", "撰写套餐对比表"),
        TraceSpanKind.Llm,
        5250,
    )
    .with_end_ms(9550)
    .with_model("Claude Opus 4.6")
    .with_tokens(5600, 1940)
    .with_cost(0.084)
    .with_io(
        "Synthesize concise feature bullets for Starter, Pro, and Enterprise plans.",
        "Generated bilingual pricing matrix with usage-based seat callouts.",
    );

    let copy_agent = trace_span_new(
        "copy_agent",
        tr_zh(zh, "Copy & benchmark agent", "文案与竞品子智能体"),
        TraceSpanKind.SubAgent,
        3100,
    )
    .with_end_ms(9650)
    .with_detail(tr_zh(zh, "3 calls", "3 次调用"))
    .with_io(
        "Compare Pro & Enterprise tier copy against 2026 SaaS benchmarks.",
        "Approved 3-tier comparison table and annual toggle copy.",
    )
    .with_child(search)
    .with_child(read_copy)
    .with_child(draft_copy);

    let stripe_fail = trace_span_new("stripe_fail", "stripe.prices.list", TraceSpanKind.Tool, 5950)
        .with_end_ms(7050)
        .with_icon("stripe")
        .with_detail(tr_zh(zh, "timeout (retry #1)", "超时（重试 #1）"))
        .with_cost(0.002)
        .with_io("{ \"active\": true, \"limit\": 20 }", "HTTP 504")
        .with_error("504 Gateway Timeout from api.stripe.com/v1/prices — scheduled automatic retry.");

    let stripe_ok = trace_span_new("stripe_ok", "stripe.prices.list", TraceSpanKind.Tool, 7200)
        .with_end_ms(8250)
        .with_icon("stripe")
        .with_detail("12 active prices")
        .with_tokens(310, 790)
        .with_cost(0.004)
        .with_io(
            "{ \"active\": true, \"limit\": 20 }",
            "12 active USD/EUR price objects matched",
        );

    let stripe_hook = trace_span_new("stripe_hook", "stripe.webhooks.verify", TraceSpanKind.Tool, 8300)
        .with_end_ms(8850)
        .with_icon("stripe")
        .with_detail("checkout.session.completed")
        .with_tokens(180, 240)
        .with_cost(0.002)
        .with_io(
            "{ \"event\": \"checkout.session.completed\" }",
            "Signing secret & endpoint 200 OK",
        );

    let validate = trace_span_new(
        "validate",
        tr_zh(zh, "Validate checkout diff", "校验结账配置差异"),
        TraceSpanKind.Llm,
        8900,
    )
    .with_status(TraceSpanStatus.Running)
    .with_model("GPT-5")
    .with_tokens(2890, 640)
    .with_cost(0.019)
    .with_io(
        "Confirm every UI plan button maps to a verified Stripe price_id.",
        "Checking annual Pro coupon binding (11 of 12 verified)…",
    );

    let billing_agent = trace_span_new(
        "billing_agent",
        tr_zh(zh, "Checkout verifier", "结账核验子智能体"),
        TraceSpanKind.SubAgent,
        5800,
    )
    .with_status(TraceSpanStatus.Running)
    .with_detail("Stripe")
    .with_io(
        "Verify live Stripe price IDs and validate webhook signature handling.",
        "Retried transient 504; streaming final checkout diff…",
    )
    .with_child(stripe_fail)
    .with_child(stripe_ok)
    .with_child(stripe_hook)
    .with_child(validate);

    trace_span_new(
        "run",
        tr_zh(zh, "Orchestrator", "主控编排器"),
        TraceSpanKind.Agent,
        0,
    )
    .with_status(TraceSpanStatus.Running)
    .with_input(tr_zh(
        zh,
        "Launch the new pricing page and verify Stripe checkout",
        "上线新版定价页并核验 Stripe 结账链路",
    ))
    .with_child(plan)
    .with_child(copy_agent)
    .with_child(billing_agent)
}

// --- Main Stateful Component (`TraceWaterfall`, backwards-compatible `type State = TraceWaterfall`) ---

struct TraceWaterfall {
    id_str: u8[..48] = [],
    has_title: bool = false,
    title: u8[..80] = [],
    spans: TraceSpanRecord[..24] = [],
    using_default_root: bool = true,
    default_root_zh: bool = false,
    has_now_override: bool = false,
    now_override_ms: i64 = 0,
    base_now_ms: i64 = 10400,
    min_range_ms: i64 = 12000,
    mark_slowest: bool = true,
    collapsed: u8[..48][..24] = [],
    has_open: bool = false,
    open_id: u8[..48] = [],
    has_hovered: bool = false,
    hovered_id: u8[..48] = [],
    tokens_mode: bool = false,
    focused_row: i64 = 0,
    loading: bool = false,
    empty: bool = false,
    has_clock_init: bool = false,
    started_at_secs: f64 = 0.0,
    measured_width: f32 = DEFAULT_WIDTH,
    measured_track_w: f32 = 0.0,
    last_viewport_w: f32 = 0.0,
    events: TraceWaterfallEvent[..32] = [],
}

type State = TraceWaterfall;

fn new(id: const u8[:] = "trace-waterfall") -> TraceWaterfall {
    let root = default_trace_root(false);
    TraceWaterfall {
        id_str: buf48(if id.len > 0 { id } else { "trace-waterfall" }),
        has_title: false,
        title: [],
        spans: unpack_trace_tree(root),
        using_default_root: true,
        default_root_zh: false,
        has_now_override: false,
        now_override_ms: 0,
        base_now_ms: 10400,
        min_range_ms: 12000,
        mark_slowest: true,
        collapsed: [],
        has_open: false,
        open_id: [],
        has_hovered: false,
        hovered_id: [],
        tokens_mode: false,
        focused_row: 0,
        loading: false,
        empty: false,
        has_clock_init: false,
        started_at_secs: 0.0,
        measured_width: DEFAULT_WIDTH,
        measured_track_w: 0.0,
        last_viewport_w: 0.0,
        events: [],
    }
}

fn with_title(m: TraceWaterfall, title: const u8[:]) -> TraceWaterfall {
    var out = m;
    out.has_title = title.len > 0;
    out.title = buf80(title);
    out
}

fn with_root(m: TraceWaterfall, root: TraceSpan) -> TraceWaterfall {
    var out = m;
    out.spans = unpack_trace_tree(root);
    out.using_default_root = false;
    out.empty = false;
    out
}

fn with_now_ms(m: TraceWaterfall, now_ms: i64) -> TraceWaterfall {
    var out = m;
    if now_ms < 0 {
        out.has_now_override = false;
        out.now_override_ms = 0;
    } else {
        out.has_now_override = true;
        out.now_override_ms = now_ms;
    }
    out
}

fn with_now_ms(m: TraceWaterfall, has_now: bool, now_ms: i64) -> TraceWaterfall {
    var out = m;
    out.has_now_override = has_now;
    out.now_override_ms = if has_now { max(0, now_ms) } else { 0 };
    out
}

fn with_min_range_ms(m: TraceWaterfall, min_range_ms: i64) -> TraceWaterfall {
    var out = m;
    out.min_range_ms = max(1000, min_range_ms);
    out
}

fn with_mark_slowest(m: TraceWaterfall, mark_slowest: bool) -> TraceWaterfall {
    var out = m;
    out.mark_slowest = mark_slowest;
    out
}

fn with_collapsed(m: TraceWaterfall, ids: const (const u8[:])[:]) -> TraceWaterfall {
    var out = m;
    out.collapsed.resize(0);
    var idx: i64 = 0;
    while idx < ids.len && out.collapsed.len < MAX_COLLAPSED {
        let id_s = ids[idx];
        if id_s.len > 0 && !collapsed_list_contains(out.collapsed, id_s) {
            let next_len = out.collapsed.len + 1;
            out.collapsed.resize(next_len, []);
            out.collapsed[next_len - 1] = buf48(id_s);
        }
        idx += 1;
    }
    out
}

fn with_collapsed_id(m: TraceWaterfall, id_s: const u8[:]) -> TraceWaterfall {
    var out = m;
    if id_s.len > 0 && !collapsed_list_contains(out.collapsed, id_s) && out.collapsed.len < MAX_COLLAPSED {
        let next_len = out.collapsed.len + 1;
        out.collapsed.resize(next_len, []);
        out.collapsed[next_len - 1] = buf48(id_s);
    }
    out
}

fn with_open_id(m: TraceWaterfall, open_id: const u8[:]) -> TraceWaterfall {
    var out = m;
    if open_id.len > 0 {
        out.has_open = true;
        out.open_id = buf48(open_id);
    } else {
        out.has_open = false;
        out.open_id = [];
    }
    out
}

fn with_loading(m: TraceWaterfall, loading: bool) -> TraceWaterfall {
    var out = m;
    out.loading = loading;
    out
}

fn with_empty(m: TraceWaterfall, empty: bool) -> TraceWaterfall {
    var out = m;
    out.empty = empty;
    out
}

// --- Event Queue & Programmatic Mutators ---

fn emit_event(m: TraceWaterfall&, ev: TraceWaterfallEvent) {
    if m.events.len < MAX_EVENTS {
        let next_len = m.events.len + 1;
        m.events.resize(next_len, TraceWaterfallEvent.OpenChanged { has_open: false, open_id: [] });
        m.events[next_len - 1] = ev;
    }
}

fn take_events(m: TraceWaterfall&) -> TraceWaterfallEvent[..32] {
    let out = m.events;
    m.events.resize(0);
    out
}

fn clear_events(m: TraceWaterfall&) {
    m.events.resize(0);
}

fn is_collapsed(m: const TraceWaterfall&, target: const u8[:]) -> bool {
    collapsed_list_contains(m.collapsed, target)
}

fn open_span_id(m: const TraceWaterfall&) -> const u8[:] {
    if m.has_open { m.open_id } else { "" }
}

fn set_metric_mode(m: TraceWaterfall&, tokens_mode: bool) {
    m.tokens_mode = tokens_mode;
}

fn sorted_collapsed_copy(src: const u8[..48][:]) -> u8[..48][..24] {
    var out: u8[..48][..24] = [];
    let n = min(src.len, MAX_COLLAPSED);
    out.resize(n, []);
    var i: i64 = 0;
    while i < n {
        out[i] = src[i];
        i += 1;
    }
    // Insertion sort for deterministic Rust-matching `list.sort()` order.
    var a: i64 = 1;
    while a < out.len {
        let key = out[a];
        var b = a - 1;
        while b >= 0 && bytes_lt(key, out[b]) {
            out[b + 1] = out[b];
            b -= 1;
        }
        out[b + 1] = key;
        a += 1;
    }
    out
}

fn toggle_open(m: TraceWaterfall&, id_s: const u8[:]) {
    if m.has_open && bytes_eq(m.open_id, id_s) {
        m.has_open = false;
        m.open_id = [];
    } else if id_s.len > 0 {
        m.has_open = true;
        m.open_id = buf48(id_s);
    } else {
        m.has_open = false;
        m.open_id = [];
    }
    emit_event(m, TraceWaterfallEvent.OpenChanged {
        has_open: m.has_open,
        open_id: m.open_id,
    });
}

fn close_inspector(m: TraceWaterfall&) {
    if !m.has_open { return; }
    m.has_open = false;
    m.open_id = [];
    emit_event(m, TraceWaterfallEvent.OpenChanged {
        has_open: false,
        open_id: [],
    });
}

fn toggle_fold(m: TraceWaterfall&, id_s: const u8[:]) {
    if id_s.len == 0 { return; }
    var found: i64 = -1;
    var idx: i64 = 0;
    while idx < m.collapsed.len {
        if bytes_eq(m.collapsed[idx], id_s) {
            found = idx;
            break;
        }
        idx += 1;
    }
    if found >= 0 {
        var shift = found;
        while shift + 1 < m.collapsed.len {
            m.collapsed[shift] = m.collapsed[shift + 1];
            shift += 1;
        }
        m.collapsed.resize(m.collapsed.len - 1, []);
    } else if m.collapsed.len < MAX_COLLAPSED {
        let next_len = m.collapsed.len + 1;
        m.collapsed.resize(next_len, []);
        m.collapsed[next_len - 1] = buf48(id_s);
        // If folding hides the currently open inspector span, close it (1:1 Rust L962-976).
        if m.has_open && m.spans.len > 0 {
            let check = compute_trace_summary_records(
                m.spans,
                m.base_now_ms,
                m.min_range_ms,
                m.mark_slowest,
                m.collapsed,
            );
            var ri: i64 = 0;
            while ri < check.rows.len {
                if bytes_eq(check.rows[ri].id, m.open_id) && !check.rows[ri].visible {
                    m.has_open = false;
                    m.open_id = [];
                    emit_event(m, TraceWaterfallEvent.OpenChanged {
                        has_open: false,
                        open_id: [],
                    });
                    break;
                }
                ri += 1;
            }
        }
    }
    emit_event(m, TraceWaterfallEvent.CollapsedChanged {
        ids: sorted_collapsed_copy(m.collapsed),
    });
}

fn effective_now_ms(m: const TraceWaterfall&, elapsed_s: f32, rm: bool) -> i64 {
    if m.has_now_override {
        return m.now_override_ms;
    }
    if rm {
        return m.base_now_ms;
    }
    // Loop smoothly across 10.4s..12.2s (`base_now_ms + (elapsed * 420.0) % 1800.0`, 1:1 Rust L945).
    let raw_cycle = (elapsed_s * 420.0) % 1800.0;
    let cycle_ms = (if raw_cycle < 0.0 { raw_cycle + 1800.0 } else { raw_cycle }) as i64;
    m.base_now_ms + cycle_ms
}

fn compute_summary(m: const TraceWaterfall&, rm: bool = false, elapsed_s: f32 = 0.0) -> TraceSummary {
    let n_ms = effective_now_ms(m, elapsed_s, rm);
    compute_trace_summary_records(m.spans, n_ms, m.min_range_ms, m.mark_slowest, m.collapsed)
}

// --- Focus, Click & Keyboard Interaction Handler (1:1 Rust L984-1047) ---

fn is_tw_focused(
    ui: const kui_ui::Ui&,
    base: u64,
    m: const TraceWaterfall&,
) -> bool {
    let f = ui.focused_eid;
    if f == 0 { return false; }
    if f == base || f == mode_cost_eid(base) || f == mode_tokens_eid(base) {
        return true;
    }
    var idx: i64 = 0;
    while idx < m.spans.len {
        let sid = m.spans[idx].id;
        if f == trow_eid(base, sid) || f == tchev_eid(base, sid) || f == insp_close_eid(base, sid) {
            return true;
        }
        idx += 1;
    }
    false
}

fn handle_interactions(
    m: TraceWaterfall&,
    ui: kui_ui::Ui&,
    base: u64,
) {
    let pre_summary = compute_trace_summary_records(
        m.spans,
        m.base_now_ms,
        m.min_range_ms,
        m.mark_slowest,
        m.collapsed,
    );

    // 1. Pointer clicks (mode switch, inspector close, branch chevrons, span rows)
    var handled_activate = false;

    if ui.was_clicked(mode_cost_eid(base)) {
        m.tokens_mode = false;
        handled_activate = true;
    } else if ui.was_clicked(mode_tokens_eid(base)) {
        m.tokens_mode = true;
        handled_activate = true;
    }

    var vis_indices: i64[..24] = [];
    var ri: i64 = 0;
    while ri < pre_summary.rows.len {
        if pre_summary.rows[ri].visible {
            let next_v = vis_indices.len + 1;
            vis_indices.resize(next_v, 0);
            vis_indices[next_v - 1] = ri;
        }
        ri += 1;
    }

    if !handled_activate {
        var idx: i64 = 0;
        while idx < pre_summary.rows.len {
            let sid = pre_summary.rows[idx].id;
            if m.has_open && bytes_eq(m.open_id, sid) && ui.was_clicked(insp_close_eid(base, sid)) {
                close_inspector(m);
                handled_activate = true;
                break;
            }
            if pre_summary.rows[idx].has_children && ui.was_clicked(tchev_eid(base, sid)) {
                toggle_fold(m, sid);
                handled_activate = true;
                break;
            }
            if pre_summary.rows[idx].visible && ui.was_clicked(trow_eid(base, sid)) {
                // Sync focused_row with clicked visible row index
                var vi: i64 = 0;
                while vi < vis_indices.len {
                    if vis_indices[vi] == idx {
                        m.focused_row = vi;
                        break;
                    }
                    vi += 1;
                }
                toggle_open(m, sid);
                handled_activate = true;
                break;
            }
            idx += 1;
        }
    }

    // 2. Live hover tracking (both row body & its embedded chevron belong to the row)
    var found_hov = false;
    var hi: i64 = 0;
    while hi < pre_summary.rows.len {
        let row = pre_summary.rows[hi];
        if row.visible {
            let sid = row.id;
            if ui.is_hovered(trow_eid(base, sid))
                || (row.has_children && ui.is_hovered(tchev_eid(base, sid)))
            {
                m.has_hovered = true;
                m.hovered_id = sid;
                found_hov = true;
                break;
            }
        }
        hi += 1;
    }
    if !found_hov {
        m.has_hovered = false;
        m.hovered_id = [];
    }

    // 3. Full keyboard navigation (1:1 Rust `handle_key_down` L984-1047)
    if vis_indices.len == 0 {
        m.focused_row = 0;
        return;
    }
    if m.focused_row < 0 { m.focused_row = 0; }
    if m.focused_row >= vis_indices.len { m.focused_row = vis_indices.len - 1; }

    let focused = is_tw_focused(ui, base, m);
    if !focused { return; }

    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kn = ui.event_key_name(ev);
            // Recompute current visible list cleanly in case an earlier key folded/unfolded.
            let cur_sum = compute_trace_summary_records(
                m.spans,
                m.base_now_ms,
                m.min_range_ms,
                m.mark_slowest,
                m.collapsed,
            );
            var cur_vis: i64[..24] = [];
            var ci: i64 = 0;
            while ci < cur_sum.rows.len {
                if cur_sum.rows[ci].visible {
                    let nv = cur_vis.len + 1;
                    cur_vis.resize(nv, 0);
                    cur_vis[nv - 1] = ci;
                }
                ci += 1;
            }
            if cur_vis.len == 0 { break; }
            let cur = clamp(m.focused_row, 0, cur_vis.len - 1);
            let cur_row = cur_sum.rows[cur_vis[cur]];

            if key_is_down(kn) {
                let nxt = min(cur + 1, cur_vis.len - 1);
                m.focused_row = nxt;
                ui.set_focus(trow_eid(base, cur_sum.rows[cur_vis[nxt]].id), true);
            } else if key_is_up(kn) {
                let nxt = max(0, cur - 1);
                m.focused_row = nxt;
                ui.set_focus(trow_eid(base, cur_sum.rows[cur_vis[nxt]].id), true);
            } else if key_is_home(kn) {
                m.focused_row = 0;
                ui.set_focus(trow_eid(base, cur_sum.rows[cur_vis[0]].id), true);
            } else if key_is_end(kn) {
                let nxt = cur_vis.len - 1;
                m.focused_row = nxt;
                ui.set_focus(trow_eid(base, cur_sum.rows[cur_vis[nxt]].id), true);
            } else if key_is_right(kn) {
                if cur_row.has_children && cur_row.folded {
                    toggle_fold(m, cur_row.id);
                    ui.set_focus(trow_eid(base, cur_row.id), true);
                } else if cur_row.has_children && cur + 1 < cur_vis.len {
                    let nxt = cur + 1;
                    m.focused_row = nxt;
                    ui.set_focus(trow_eid(base, cur_sum.rows[cur_vis[nxt]].id), true);
                }
            } else if key_is_left(kn) {
                if cur_row.has_children && !cur_row.folded {
                    toggle_fold(m, cur_row.id);
                    ui.set_focus(trow_eid(base, cur_row.id), true);
                } else if cur_row.has_parent {
                    var pi: i64 = 0;
                    while pi < cur_vis.len {
                        if bytes_eq(cur_sum.rows[cur_vis[pi]].id, cur_row.parent_id) {
                            m.focused_row = pi;
                            ui.set_focus(trow_eid(base, cur_sum.rows[cur_vis[pi]].id), true);
                            break;
                        }
                        pi += 1;
                    }
                }
            } else if key_is_activate(kn) {
                // Only toggle open here if `kgpui::dispatch` did not already activate a button/row click!
                if !handled_activate && ui.focused_eid == base {
                    toggle_open(m, cur_row.id);
                    handled_activate = true;
                }
            } else if key_is_escape(kn) {
                if m.has_open {
                    close_inspector(m);
                }
            }
        }
        ev_i += 1;
    }
}

// --- Visual Sub-Builders ---

fn render_trace_running_spinner(
    ui: kui_ui::Ui&,
    elapsed_s: f32,
    rm: bool,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let angle: f32 = if rm {
        -FRAC_PI_2_F32
    } else {
        frac_f32(elapsed_s / 0.85) * TAU_F32
    };
    let sz: f32 = 12.5;
    let c: f32 = sz * 0.5;
    let r: f32 = (sz - 2.0) * 0.5;
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.add_circle(c, c, r, 28);
    pb.stroke_into(dl, 1.65, color.opacity(0.22), true);
    pb.reset();
    pb.add_arc(c, c, r, angle, angle + TAU_F32 * 0.70, 20);
    pb.stroke_into(dl, 1.65, color, true);
    kui_ui::canvas_el(ui, sz, sz, dl.vertices)
}

fn render_span_icon_tile(
    ui: kui_ui::Ui&,
    row: const FlatSpanRow&,
    p: kui::ProPalette,
) -> kui_ui::El {
    if row.has_artwork && row.artwork_key.len > 0 {
        if eq_ci(row.artwork_key, "stripe") {
            let stripe_svg = kui::pro_app_artwork("stripe");
            if stripe_svg.len > 0 {
                return kui_ui::div(ui)
                    .size(20.0)
                    .mr(8.0)
                    .flex_none()
                    .rounded(6.0)
                    .overflow_hidden()
                    .child(kui_ui::svg_el(ui, stripe_svg, 20.0, 24.0, p.ink));
            }
        }
        let art_svg = kui::pro_app_artwork(row.artwork_key);
        let bm, has_bm = kui::infer_app_brand(row.artwork_key);
        if art_svg.len > 0 || has_bm {
            let tile_bg = if p.dark { kui_ui::rgb(0x232327) } else { kui_ui::rgb(0xffffff) };
            let mark_el = if art_svg.len > 0 {
                kui_ui::svg_el(ui, art_svg, 12.0, 24.0, p.ink)
            } else {
                kui::brand_mark_el(ui, bm, 12.0, p.ink)
            };
            return kui_ui::div(ui)
                .size(20.0)
                .mr(8.0)
                .flex_none()
                .rounded(6.0)
                .bg(tile_bg)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .justify_center()
                .child(mark_el);
        }
    }

    var sq_bg = if p.dark { kui_ui::rgb(0x202630) } else { kui_ui::rgb(0xeef4fb) };
    var sq_bdr = p.blue.opacity(0.22);
    var ic = kui::ProIcon.Sparkles;
    var ic_col = p.blue;
    if row.kind == TraceSpanKind.Tool {
        sq_bg = if p.dark { kui_ui::rgb(0x1d2a30) } else { kui_ui::rgb(0xeef6fa) };
        sq_bdr = p.cyan.opacity(if p.dark { 0.24 } else { 0.22 });
        ic = infer_trace_tool_icon(row.name, row.has_detail, row.detail);
        ic_col = p.cyan;
    } else if row.kind == TraceSpanKind.Llm {
        sq_bg = if p.dark { kui_ui::rgb(0x262030) } else { kui_ui::rgb(0xf5f0fc) };
        sq_bdr = p.purple.opacity(0.22);
        ic = kui::ProIcon.Sparkles;
        ic_col = p.purple;
    }
    kui_ui::div(ui)
        .size(20.0)
        .mr(8.0)
        .flex_none()
        .rounded(6.0)
        .bg(sq_bg)
        .border_1()
        .border_color(sq_bdr)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui::pro_icon(ui, ic, 11.5, ic_col))
}

fn rolling_stat_el(
    ui: kui_ui::Ui&,
    eid: u64,
    value: f64,
    decimals: i64,
    prefix: const u8[:],
    suffix: const u8[:],
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let txt = format_fixed_f64(shown, decimals, prefix, suffix);
    kui_ui::text_el(ui, txt)
        .relative()
        .top(dy)
        .text_size(15.0)
        .font_medium()
        .text_color(color)
        .whitespace_nowrap()
}

fn rolling_duration_stat_el(
    ui: kui_ui::Ui&,
    eid: u64,
    total_ms: i64,
    color: kgpui::Hsla,
) -> kui_ui::El {
    if total_ms >= 60000 {
        let shown, dy = kui::pro_rolling_value(ui, eid, total_ms);
        let txt = format_span_ms(floor(max(0.0, shown) + 0.5) as i64);
        return kui_ui::text_el(ui, txt)
            .relative()
            .top(dy)
            .text_size(15.0)
            .font_medium()
            .text_color(color)
            .whitespace_nowrap();
    }
    if total_ms < 1000 {
        return rolling_stat_el(ui, eid, total_ms, 0, "", "ms", color);
    }
    rolling_stat_el(ui, eid, total_ms / 1000.0, 1, "", "s", color)
}

fn build_stat_cell(
    ui: kui_ui::Ui&,
    base: u64,
    summary: const TraceSummary&,
    idx: i64,
    cost_dec: i64,
    tok_val: f64,
    tok_dec: i64,
    tok_sfx: const u8[:],
    is_stack: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let lbl: const u8[:] = if idx == 0 { tr_zh(zh, "DURATION", "总耗时") }
        else if idx == 1 { tr_zh(zh, "COST", "总费用") }
        else if idx == 2 { tr_zh(zh, "TOKENS", "TOKEN") }
        else if idx == 3 { tr_zh(zh, "LLM CALLS", "模型调用") }
        else if idx == 4 { tr_zh(zh, "TOOL CALLS", "工具调用") }
        else { tr_zh(zh, "ERRORS", "错误数") };

    let val_color = if idx == 5 && summary.error_count > 0 { p.red_ink } else { p.ink };
    let val_el = if idx == 0 {
        rolling_duration_stat_el(ui, stat_roll_eid(base, 0), summary.total_duration_ms, val_color)
    } else if idx == 1 {
        rolling_stat_el(ui, stat_roll_eid(base, 1), summary.total_cost, cost_dec, "$", "", val_color)
    } else if idx == 2 {
        rolling_stat_el(ui, stat_roll_eid(base, 2), tok_val, tok_dec, "", tok_sfx, val_color)
    } else if idx == 3 {
        rolling_stat_el(ui, stat_roll_eid(base, 3), summary.llm_calls, 0, "", "", val_color)
    } else if idx == 4 {
        rolling_stat_el(ui, stat_roll_eid(base, 4), summary.tool_calls, 0, "", "", val_color)
    } else {
        rolling_stat_el(ui, stat_roll_eid(base, 5), summary.error_count, 0, "", "", val_color)
    };

    let show_left_sep = if is_stack { (idx % 3) != 0 } else { idx > 0 };
    var cell = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_col()
        .gap(2.0);
    if is_stack {
        cell = cell.px_pad(12.0);
    } else {
        cell = cell.pl(if idx == 0 { 22.0 } else { 14.0 }).pr(12.0);
    }
    if show_left_sep {
        cell = cell.border_l_1().border_color(p.line);
    }
    cell
        .child(
            kui_ui::text_el(ui, lbl)
                .text_size(10.5)
                .font_medium()
                .text_color(p.muted)
                .truncate(),
        )
        .child(val_el)
}

fn build_stats_strip(
    ui: kui_ui::Ui&,
    base: u64,
    summary: const TraceSummary&,
    is_stack: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let cost_dec: i64 = if summary.total_cost < 0.01 && summary.total_cost > 0.000001 {
        4
    } else if summary.total_cost < 1.0 {
        3
    } else {
        2
    };
    let tok_val: f64 = if summary.total_tokens < 1000 {
        summary.total_tokens
    } else {
        summary.total_tokens / 1000.0
    };
    let tok_dec: i64 = if summary.total_tokens < 1000 || summary.total_tokens >= 100000 { 0 } else { 1 };
    let tok_sfx: const u8[:] = if summary.total_tokens < 1000 { "" } else { "k" };

    if is_stack {
        let row_top = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .items_start()
            .child(build_stat_cell(ui, base, summary, 0, cost_dec, tok_val, tok_dec, tok_sfx, true, zh, p))
            .child(build_stat_cell(ui, base, summary, 1, cost_dec, tok_val, tok_dec, tok_sfx, true, zh, p))
            .child(build_stat_cell(ui, base, summary, 2, cost_dec, tok_val, tok_dec, tok_sfx, true, zh, p));
        let row_bot = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .items_start()
            .child(build_stat_cell(ui, base, summary, 3, cost_dec, tok_val, tok_dec, tok_sfx, true, zh, p))
            .child(build_stat_cell(ui, base, summary, 4, cost_dec, tok_val, tok_dec, tok_sfx, true, zh, p))
            .child(build_stat_cell(ui, base, summary, 5, cost_dec, tok_val, tok_dec, tok_sfx, true, zh, p));
        return kui_ui::div(ui)
            .w_full()
            .py_pad(12.0)
            .border_b_1()
            .border_color(p.line)
            .flex_col()
            .gap(10.0)
            .child(row_top)
            .child(row_bot);
    }

    kui_ui::div(ui)
        .w_full()
        .py_pad(12.0)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .items_start()
        .child(build_stat_cell(ui, base, summary, 0, cost_dec, tok_val, tok_dec, tok_sfx, false, zh, p))
        .child(build_stat_cell(ui, base, summary, 1, cost_dec, tok_val, tok_dec, tok_sfx, false, zh, p))
        .child(build_stat_cell(ui, base, summary, 2, cost_dec, tok_val, tok_dec, tok_sfx, false, zh, p))
        .child(build_stat_cell(ui, base, summary, 3, cost_dec, tok_val, tok_dec, tok_sfx, false, zh, p))
        .child(build_stat_cell(ui, base, summary, 4, cost_dec, tok_val, tok_dec, tok_sfx, false, zh, p))
        .child(build_stat_cell(ui, base, summary, 5, cost_dec, tok_val, tok_dec, tok_sfx, false, zh, p))
}

fn build_inspector(
    ui: kui_ui::Ui&,
    base: u64,
    row: const FlatSpanRow&,
    is_open: bool,
    depth: i64,
    pad_l: f32,
    pad_r: f32,
    is_stack: bool,
    zh: bool,
    p: kui::ProPalette,
    card_bg: kgpui::Hsla,
) -> kui_ui::El {
    let fold_amt = kui::pro_phase(ui, tfold_phase_eid(base, row.id), is_open, 0.24, 0.24);
    let pop_amt = kui::pro_phase(ui, tpop_eid(base, row.id), is_open, 0.20, 0.15);
    if !is_open && fold_amt <= 0.003 {
        return kui_ui::div(ui);
    }

    let kind_lbl = span_kind_label(row.kind, zh);
    let range_str = fmt_range(row.start_ms, row.end_ms);
    let subtitle = fmt_inspector_subtitle(kind_lbl, row.has_model, row.model, range_str);

    let span_is_done = row.status == TraceSpanStatus.Done;
    let st_bg = match row.status {
        Running => p.accent_soft,
        Done => p.green_soft,
        Failed => p.red_soft,
    };
    let st_fg = match row.status {
        Running => p.blue,
        Done => p.green_ink,
        Failed => p.red_ink,
    };
    let st_lbl = span_status_label(row.status, zh);

    let dur_val = format_span_ms(row.duration_ms);
    let cost_val = format_span_usd(row.cost);
    let tok_val = fmt_tok_detail(row.tokens_in, row.tokens_out);
    let wash_bg = kui::pro_mix_color(card_bg, p.ink, if p.dark { 0.035 } else { 0.025 });

    let in_lbl: const u8[:] = match row.kind {
        Llm => tr_zh(zh, "PROMPT", "提示词"),
        Tool => tr_zh(zh, "INPUT", "输入参数"),
        _ => tr_zh(zh, "TASK", "任务目标"),
    };
    let out_lbl: const u8[:] = match row.kind {
        Llm => tr_zh(zh, "RESPONSE", "模型回复"),
        Tool => tr_zh(zh, "OUTPUT", "返回结果"),
        _ => tr_zh(zh, "SUMMARY", "阶段汇总"),
    };

    var st_badge = kui_ui::div(ui)
        .h(18.0)
        .px_pad(6.0)
        .flex_none()
        .rounded(4.0)
        .bg(st_bg)
        .flex_row()
        .items_center()
        .gap(4.0);
    if span_is_done {
        st_badge = st_badge.child(kui::pro_check_draw(
            ui,
            insp_chk_eid(base, row.id),
            true,
            12.0,
            false,
            st_fg,
        ));
    }
    st_badge = st_badge.child(
        kui_ui::text_el(ui, st_lbl)
            .text_size(11.0)
            .font_medium()
            .text_color(st_fg)
            .whitespace_nowrap(),
    );

    let close_btn = kui_ui::div(ui)
        .id_u64(insp_close_eid(base, row.id))
        .role(kgpui::Role.Button)
        .aria_label(tr_zh(zh, "Close span inspector", "关闭跨度详情"))
        .tab_index(0)
        .size(24.0)
        .flex_none()
        .rounded(5.0)
        .hover_bg(p.hover)
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .child(kui::pro_icon(ui, kui::ProIcon.Close, 12.0, p.muted));

    let hdr_row = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .child(
                    kui_ui::text_el(ui, row.name)
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.strong)
                        .truncate(),
                )
                .child(
                    kui_ui::text_el(ui, subtitle)
                        .text_size(11.5)
                        .text_color(p.muted)
                        .truncate(),
                ),
        )
        .child(st_badge)
        .child(close_btn);

    let metrics_strip = kui_ui::div(ui)
        .w_full()
        .px_pad(10.0)
        .py_pad(8.0)
        .rounded(8.0)
        .bg(wash_bg)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .flex_wrap()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w(72.0)
                .flex_col()
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "DURATION", "耗时"))
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, dur_val)
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w(72.0)
                .flex_col()
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "COST", "费用"))
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, cost_val)
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w(110.0)
                .flex_col()
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "TOKENS", "TOKEN"))
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, tok_val)
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        );

    var card = kui_ui::div(ui)
        .w_full()
        .p(12.0)
        .rounded(10.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line_strong)
        .flex_col()
        .gap(10.0)
        .child(hdr_row)
        .child(metrics_strip);

    if row.has_error && row.error.len > 0 {
        card = card.child(
            kui_ui::div(ui)
                .w_full()
                .p(9.0)
                .rounded(8.0)
                .bg(p.red_soft)
                .flex_row()
                .items_start()
                .gap(8.0)
                .child(kui::pro_icon(ui, kui::ProIcon.AlertTriangle, 14.0, p.red_ink))
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .child(
                            kui_ui::text_el(ui, row.error)
                                .text_size(12.0)
                                .text_color(p.red_ink),
                        ),
                ),
        );
    }

    let show_in = row.has_input && row.input.len > 0;
    let show_out = row.has_output && row.output.len > 0;
    if show_in || show_out {
        var io_box = kui_ui::div(ui).w_full().gap(10.0);
        if is_stack {
            io_box = io_box.flex_col();
        } else {
            io_box = io_box.flex_row().items_start();
        }
        if show_in {
            var in_col = kui_ui::div(ui).min_w_0().flex_col().gap(2.0);
            if is_stack { in_col = in_col.w_full(); } else { in_col = in_col.flex_1(); }
            in_col = in_col
                .child(
                    kui_ui::text_el(ui, in_lbl)
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.muted),
                )
                .child(
                    kui_ui::text_el(ui, row.input)
                        .text_size(12.0)
                        .line_height(16.5)
                        .text_color(p.text),
                );
            io_box = io_box.child(in_col);
        }
        if show_out {
            var out_col = kui_ui::div(ui).min_w_0().flex_col().gap(2.0);
            if is_stack { out_col = out_col.w_full(); } else { out_col = out_col.flex_1(); }
            out_col = out_col
                .child(
                    kui_ui::text_el(ui, out_lbl)
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.muted),
                )
                .child(
                    kui_ui::text_el(ui, row.output)
                        .text_size(12.0)
                        .line_height(16.5)
                        .text_color(p.text),
                );
            io_box = io_box.child(out_col);
        }
        card = card.child(io_box);
    }

    let indent_l: f32 = pad_l + depth * 14.0 + (if is_stack { 6.0 } else { 20.0 });
    let pop_wrap = kui_ui::div(ui)
        .relative()
        .w_full()
        .top(5.0 * (1.0 - pop_amt))
        .opacity(pop_amt)
        .child(card);
    let insp_outer = kui_ui::div(ui)
        .w_full()
        .pl(indent_l)
        .pr(pad_r)
        .py_pad(6.0)
        .child(pop_wrap);

    kui::pro_fold(ui, tfold_eid(base, row.id), fold_amt, 148.0, insp_outer)
}

fn build_span_row_unit(
    ui: kui_ui::Ui&,
    base: u64,
    m: const TraceWaterfall&,
    row: const FlatSpanRow&,
    summary: const TraceSummary&,
    my_vis_idx: i64,
    any_hov: f32,
    axis_ms: f32,
    track_w: f32,
    name_w: f32,
    pad_l: f32,
    pad_r: f32,
    col_gap: f32,
    is_stack: bool,
    hide_detail: bool,
    elapsed_s: f32,
    sweep_phase: f32,
    glow_alpha: f32,
    zh: bool,
    rm: bool,
    p: kui::ProPalette,
    card_bg: kgpui::Hsla,
) -> kui_ui::El {
    let is_open = m.has_open && bytes_eq(m.open_id, row.id);
    let is_hov = m.has_hovered && bytes_eq(m.hovered_id, row.id);
    let is_slowest = summary.has_slowest && bytes_eq(summary.slowest_id, row.id);

    let hov_amt = kui::pro_spring_f32(
        ui,
        hov_eid(base, row.id),
        if is_hov || is_open { 1.0 } else { 0.0 },
        0.20,
    );
    let row_dim = 1.0 - 0.28 * any_hov * (1.0 - hov_amt);

    var bar_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.07) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.045) };
    var bar_edge = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.14) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.10) };
    var bar_ink = p.text;
    var mark_c = p.muted;
    if row.status == TraceSpanStatus.Failed {
        bar_bg = p.red.opacity(if p.dark { 0.17 } else { 0.10 });
        bar_edge = p.red.opacity(if p.dark { 0.40 } else { 0.34 });
        bar_ink = p.red_ink;
        mark_c = p.red.opacity(0.74);
    } else if row.kind == TraceSpanKind.Llm {
        bar_bg = p.purple.opacity(if p.dark { 0.16 } else { 0.10 });
        bar_edge = p.purple.opacity(if p.dark { 0.38 } else { 0.30 });
        bar_ink = p.purple;
        mark_c = p.purple.opacity(0.78);
    } else if row.kind == TraceSpanKind.Tool {
        bar_bg = p.cyan.opacity(if p.dark { 0.14 } else { 0.09 });
        bar_edge = p.cyan.opacity(if p.dark { 0.34 } else { 0.28 });
        bar_ink = p.cyan;
        mark_c = p.cyan.opacity(0.70);
    }

    let raw_s = clamp(row.start_ms / axis_ms, 0.0, 0.99);
    let raw_d = clamp(row.duration_ms / axis_ms, 0.004, 1.0 - raw_s);
    let s_frac = clamp(kui::pro_spring_f32(ui, ts_eid(base, row.id), raw_s, 0.28), 0.0, 0.99);
    let d_frac = clamp(kui::pro_spring_f32(ui, td_eid(base, row.id), raw_d, 0.28), 0.004, 1.0 - s_frac);

    let base_bar_h: f32 = if is_stack { 10.0 } else { 14.0 };
    let bar_h = base_bar_h + 1.5 * hov_amt;
    let th: f32 = if is_stack { 12.0 } else { 30.0 };
    let tw = max(12.0, track_w);
    let bx = clamp(s_frac * tw, 0.0, max(0.0, tw - 3.0));
    let bw = min(max(3.0, d_frac * tw), max(0.0, tw - bx));
    let by = (th - bar_h) * 0.5;

    let fill_alpha = (if row.folded { 0.78 } else { 1.0 }) * row_dim;
    let bar_border = kui::pro_mix_color(bar_edge, mark_c, hov_amt);

    // Build timeline bar & embedded folded child marks & live gradient tip inside `track_box`
    var track_box = kui_ui::div(ui)
        .relative()
        .w_full()
        .h(th)
        .overflow_hidden();

    // Main span bar quad (exact analytical SDF + 1px solid border)
    track_box = track_box.child(
        kui_ui::div(ui)
            .absolute()
            .left(bx)
            .top(by)
            .w(bw)
            .h(bar_h)
            .rounded(3.5)
            .bg(bar_bg.opacity(bar_bg.a * fill_alpha))
            .border_1()
            .border_color(bar_border.opacity(bar_border.a * row_dim)),
    );

    // Folded parent bar embeds colored mini-marks for its collapsed leaf calls
    if row.folded && row.folded_marks.len > 0 {
        let mh: f32 = if bar_h <= 10.0 { 4.0 } else { 5.0 };
        let my = (th - mh) * 0.5;
        let llm_mc = p.purple.opacity(0.80);
        let tool_mc = p.cyan.opacity(0.75);
        let err_mc = p.red.opacity(0.80);
        let agent_mc = p.muted;
        var mi: i64 = 0;
        while mi < row.folded_marks.len {
            let fm = row.folded_marks[mi];
            let mx = clamp((fm.start_ms / axis_ms) * tw, bx, max(bx, bx + bw - 2.0));
            let mw = min(max(2.5, (fm.dur_ms / axis_ms) * tw), max(2.0, bx + bw - mx));
            let mc = if fm.failed {
                err_mc
            } else if fm.kind == TraceSpanKind.Llm {
                llm_mc
            } else if fm.kind == TraceSpanKind.Tool {
                tool_mc
            } else {
                agent_mc
            };
            track_box = track_box.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(mx)
                    .top(my)
                    .w(mw)
                    .h(mh)
                    .rounded(1.5)
                    .bg(mc.opacity(mc.a * row_dim)),
            );
            mi += 1;
        }
    }

    // Active running sweep sheen + 18px horizontal linear_gradient tip glow
    if row.status == TraceSpanStatus.Running && !rm {
        let sweep_w = clamp(bw * 0.45, 12.0, 56.0);
        let sx = -sweep_w + sweep_phase * (bw + sweep_w * 2.0);
        let sl = max(0.0, sx);
        let sr = min(bw, sx + sweep_w);
        if sr > sl + 1.0 {
            track_box = track_box.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(bx + sl)
                    .top(by + 1.0)
                    .w(sr - sl)
                    .h(max(1.0, bar_h - 2.0))
                    .bg(card_bg.opacity(0.42)),
            );
        }
        let tip_w = min(18.0, bw);
        track_box = track_box.child(
            kui_ui::div(ui)
                .absolute()
                .left(bx + bw - tip_w)
                .top(by)
                .w(tip_w)
                .h(bar_h)
                .rounded(3.5)
                .bg_gradient(bar_edge.opacity(0.0), mark_c.opacity(0.55 * glow_alpha), 0.0),
        );
    }

    // Inline duration/cost/token tag + compact SLOWEST pill INSIDE the timeline track (desktop)
    let span_tot_tok = row.tokens_in + row.tokens_out;
    let tag_text = fmt_span_tag(row.duration_ms, row.cost, span_tot_tok, m.tokens_mode);

    if !is_stack {
        let end_frac = clamp(s_frac + d_frac, 0.0, 1.0);
        let place_after = end_frac < 0.78;
        let place_inside = !place_after && d_frac > 0.30;

        let tag_color = if row.status == TraceSpanStatus.Failed {
            p.red_ink
        } else if place_inside {
            bar_ink
        } else {
            p.text
        };

        var tag_chip = kui_ui::div(ui)
            .h(18.0)
            .px_pad(4.0)
            .rounded(4.0)
            .flex_row()
            .items_center()
            .gap(5.0);
        if !is_open && !place_inside {
            tag_chip = tag_chip.bg(card_bg.opacity(0.92));
        }
        tag_chip = tag_chip.child(
            kui_ui::text_el(ui, tag_text)
                .text_size(11.5)
                .text_color(tag_color)
                .whitespace_nowrap(),
        );
        if is_slowest {
            tag_chip = tag_chip.child(
                kui_ui::div(ui)
                    .h(15.0)
                    .px_pad(4.5)
                    .flex_none()
                    .rounded(3.5)
                    .bg(p.amber_soft)
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, tr_zh(zh, "SLOWEST", "最慢"))
                            .text_size(9.5)
                            .font_medium()
                            .text_color(p.amber_ink)
                            .whitespace_nowrap(),
                    ),
            );
        }

        if place_after {
            let tag_x = end_frac * tw + 4.0;
            track_box = track_box.child(
                kui_ui::div(ui)
                    .absolute()
                    .top(6.0)
                    .left(tag_x)
                    .child(tag_chip),
            );
        } else if place_inside {
            let tag_r = max(0.0, (1.0 - end_frac) * tw) + 6.0;
            track_box = track_box.child(
                kui_ui::div(ui)
                    .absolute()
                    .top(6.0)
                    .right(tag_r)
                    .child(tag_chip),
            );
        } else {
            let tag_r = max(0.0, (1.0 - s_frac) * tw) + 4.0;
            track_box = track_box.child(
                kui_ui::div(ui)
                    .absolute()
                    .top(6.0)
                    .right(tag_r)
                    .child(tag_chip),
            );
        }
    }

    // Left name tree cell (indent guides + chevron + icon tile + title/detail + badges, ALL inside row_btn!)
    let depth = min(row.level, if is_stack { 5 } else { 8 });
    var guides = kui_ui::div(ui).h_full().flex_none().flex_row().items_stretch();
    var gi: i64 = 0;
    while gi < depth {
        guides = guides.child(
            kui_ui::div(ui)
                .w(14.0)
                .h_full()
                .flex_row()
                .justify_center()
                .child(kui_ui::div(ui).w(1.0).h_full().bg(p.line)),
        );
        gi += 1;
    }

    let chev_el = if row.has_children {
        kui_ui::div(ui)
            .id_u64(tchev_eid(base, row.id))
            .role(kgpui::Role.Button)
            .aria_label(if row.folded {
                tr_zh(zh, "Expand span branch", "展开调用分支")
            } else {
                tr_zh(zh, "Fold span branch", "折叠调用分支")
            })
            .expanded(!row.folded)
            .tab_index(0)
            .w(16.0)
            .h(20.0)
            .mr(4.0)
            .flex_none()
            .rounded(4.0)
            .hover_bg(p.chip)
            .focus_ring(p.focus)
            .flex_row()
            .items_center()
            .justify_center()
            .cursor_pointer()
            .child(kui::pro_icon(
                ui,
                if row.folded { kui::ProIcon.ChevronRight } else { kui::ProIcon.ChevronDown },
                12.0,
                p.muted,
            ))
    } else {
        kui_ui::div(ui).w(16.0).mr(4.0).flex_none()
    };

    let icon_tile = render_span_icon_tile(ui, row, p);

    let max_title_w = if is_stack {
        max(72.0, track_w - depth * 14.0 - 186.0)
    } else {
        max(118.0, name_w - depth * 14.0 - 56.0)
    };
    let title_color = if row.has_children { p.strong } else { p.ink };
    var title_row = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .overflow_hidden()
        .flex_row()
        .items_center()
        .gap(6.0);
    if !hide_detail && row.has_detail && row.detail.len > 0 {
        title_row = title_row
            .child(
                kui_ui::text_el(ui, row.name)
                    .flex_shrink_0()
                    .max_w(max_title_w)
                    .text_size(13.0)
                    .font_medium()
                    .text_color(title_color)
                    .truncate(),
            )
            .child(
                kui_ui::text_el(ui, row.detail)
                    .flex_1()
                    .min_w_0()
                    .text_size(12.0)
                    .text_color(p.muted)
                    .truncate(),
            );
    } else {
        title_row = title_row.child(
            kui_ui::text_el(ui, row.name)
                .flex_1()
                .min_w_0()
                .text_size(13.0)
                .font_medium()
                .text_color(title_color)
                .truncate(),
        );
    }

    var name_cell = kui_ui::div(ui)
        .flex_none()
        .min_w_0()
        .flex_row()
        .items_center();
    if is_stack {
        name_cell = name_cell.w_full().h(28.0);
    } else {
        name_cell = name_cell.w(name_w).h(30.0);
    }
    name_cell = name_cell
        .child(guides)
        .child(chev_el)
        .child(icon_tile)
        .child(title_row);

    if row.has_children && row.folded {
        let pn = fmt_plus_n(row.descendant_calls);
        name_cell = name_cell.child(
            kui_ui::div(ui)
                .ml(6.0)
                .h(18.0)
                .px_pad(5.0)
                .flex_none()
                .rounded(4.0)
                .bg(p.chip)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, pn)
                        .text_size(11.0)
                        .font_medium()
                        .text_color(p.text)
                        .whitespace_nowrap(),
                ),
        );
    }

    if row.status == TraceSpanStatus.Running {
        name_cell = name_cell.child(
            kui_ui::div(ui)
                .ml(4.0)
                .flex_none()
                .child(render_trace_running_spinner(ui, elapsed_s, rm, p.blue)),
        );
    } else if row.status == TraceSpanStatus.Failed {
        name_cell = name_cell.child(
            kui_ui::div(ui)
                .ml(4.0)
                .flex_none()
                .child(kui::pro_icon(ui, kui::ProIcon.AlertTriangle, 12.5, p.red_ink)),
        );
    }

    if is_stack {
        var stack_meta = kui_ui::div(ui)
            .ml(8.0)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(5.0)
            .child(
                kui_ui::text_el(ui, tag_text)
                    .text_size(12.0)
                    .text_color(if row.status == TraceSpanStatus.Failed { p.red_ink } else { p.text })
                    .whitespace_nowrap(),
            );
        if is_slowest {
            stack_meta = stack_meta.child(
                kui_ui::div(ui)
                    .h(15.0)
                    .px_pad(4.0)
                    .flex_none()
                    .rounded(3.5)
                    .bg(p.amber_soft)
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, tr_zh(zh, "SLOWEST", "最慢"))
                            .text_size(9.5)
                            .font_medium()
                            .text_color(p.amber_ink)
                            .whitespace_nowrap(),
                    ),
            );
        }
        name_cell = name_cell.child(stack_meta);
    }

    // Full-row hover/selection body spanning entire card width (indent + chevron + name + timeline)
    let sel_bg = p.accent_soft.opacity(if p.dark { 0.45 } else { 0.55 });
    let aria = fmt_row_aria(
        row.name,
        span_kind_label(row.kind, zh),
        span_status_label(row.status, zh),
        row.duration_ms,
    );
    let is_tab_row = my_vis_idx >= 0 && my_vis_idx == m.focused_row;

    var row_btn = kui_ui::div(ui)
        .id_u64(trow_eid(base, row.id))
        .role(kgpui::Role.ListBoxOption)
        .aria_label(aria)
        .expanded(is_open)
        .selected(is_open)
        .tab_index(if is_tab_row { 0 } else { -1 })
        .w_full()
        .pl(pad_l)
        .pr(pad_r)
        .bg(if is_open { sel_bg } else { kgpui::transparent_black() })
        .hover_bg(p.hover)
        .focus_ring(p.focus)
        .cursor_pointer();

    if !is_stack {
        row_btn = row_btn
            .h(30.0)
            .flex_row()
            .items_center()
            .gap(col_gap)
            .child(name_cell)
            .child(kui_ui::div(ui).flex_1().min_w_0().child(track_box));
    } else {
        row_btn = row_btn
            .py_pad(4.0)
            .flex_col()
            .gap(2.0)
            .child(name_cell)
            .child(track_box);
    }

    let insp_el = build_inspector(
        ui,
        base,
        row,
        is_open,
        depth,
        pad_l,
        pad_r,
        is_stack,
        zh,
        p,
        card_bg,
    );

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .child(row_btn)
        .child(insp_el)
}

recursive fn pack_trace_branches(
    ui: kui_ui::Ui&,
    cursor: i64&,
    min_level: i64,
    summary: const TraceSummary&,
    vis_idx_map: const i64[:],
    base: u64,
    m: const TraceWaterfall&,
    any_hov: f32,
    axis_ms: f32,
    track_w: f32,
    name_w: f32,
    pad_l: f32,
    pad_r: f32,
    col_gap: f32,
    is_stack: bool,
    hide_detail: bool,
    elapsed_s: f32,
    sweep_phase: f32,
    glow_alpha: f32,
    zh: bool,
    rm: bool,
    p: kui::ProPalette,
    card_bg: kgpui::Hsla,
) -> kui_ui::El, i64 {
    var col = kui_ui::div(ui).w_full().flex_col();
    var count: i64 = 0;

    while cursor < summary.rows.len && summary.rows[cursor].level >= min_level {
        let idx = cursor;
        cursor += 1;
        let row = summary.rows[idx];
        let row_unit = build_span_row_unit(
            ui,
            base,
            m,
            row,
            summary,
            vis_idx_map[idx],
            any_hov,
            axis_ms,
            track_w,
            name_w,
            pad_l,
            pad_r,
            col_gap,
            is_stack,
            hide_detail,
            elapsed_s,
            sweep_phase,
            glow_alpha,
            zh,
            rm,
            p,
            card_bg,
        );
        count += 1;

        if row.has_children && cursor < summary.rows.len && summary.rows[cursor].level > row.level {
            let is_expanded = !row.folded;
            let branch_amt = kui::pro_phase(ui, tbranch_phase_eid(base, row.id), is_expanded, 0.24, 0.24);
            if is_expanded || branch_amt > 0.003 {
                let child_col, child_cnt = pack_trace_branches(
                    ui,
                    cursor,
                    row.level + 1,
                    summary,
                    vis_idx_map,
                    base,
                    m,
                    any_hov,
                    axis_ms,
                    track_w,
                    name_w,
                    pad_l,
                    pad_r,
                    col_gap,
                    is_stack,
                    hide_detail,
                    elapsed_s,
                    sweep_phase,
                    glow_alpha,
                    zh,
                    rm,
                    p,
                    card_bg,
                );
                let row_h_est: f32 = if is_stack { 50.0 } else { 30.0 };
                let est_h = max(row_h_est, child_cnt * row_h_est);
                let folded_branch = kui::pro_fold(ui, tbranch_eid(base, row.id), branch_amt, est_h, child_col);
                col = col.child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_col()
                        .child(row_unit)
                        .child(folded_branch),
                );
            } else {
                // Fully collapsed branch: skip mounting hidden descendant rows cleanly.
                while cursor < summary.rows.len && summary.rows[cursor].level > row.level {
                    cursor += 1;
                }
                col = col.child(row_unit);
            }
        } else {
            col = col.child(row_unit);
        }
    }

    return col, count;
}

// --- Main Render Entrypoint (1:1 Rust `TraceWaterfall::render`) ---

fn render(m: TraceWaterfall&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = is_zh(ui);
    let now = kui_ui::now_secs();
    if !m.has_clock_init {
        m.started_at_secs = now;
        m.has_clock_init = true;
    }
    let elapsed_s: f32 = max(0.0, (now - m.started_at_secs) as f32);
    let base = root_eid(m.id_str);
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };

    // Keep default sample trace synchronized with runtime EN/ZH locale toggles.
    if m.using_default_root && m.default_root_zh != zh {
        let def_root = default_trace_root(zh);
        m.spans = unpack_trace_tree(def_root);
        m.default_root_zh = zh;
    }

    // 1. Responsive width sensing (1:1 Rust `measured_w`, `is_stack < 560`, `hide_detail < 360`)
    let same_vp = m.last_viewport_w > 0.5 && abs(m.last_viewport_w - ui.viewport_w) < 0.5;
    m.last_viewport_w = ui.viewport_w;
    let meas_w = ui.bounds_of(base).size.width;
    let width: f32 = if same_vp && meas_w > 40.0 {
        min(meas_w, if ui.viewport_w > 40.0 { ui.viewport_w } else { meas_w })
    } else if ui.viewport_w > 40.0 {
        ui.viewport_w
    } else {
        m.measured_width
    };
    if abs(width - m.measured_width) > 1.0 {
        m.measured_width = width;
        ui.request_animation_frame();
    }
    let width_px = max(280.0, m.measured_width);
    let is_stack = width_px < STACK_BP;
    let hide_detail = width_px < HIDE_DETAIL_BP;

    let title_str: const u8[:] = if m.has_title && m.title.len > 0 {
        m.title
    } else {
        tr_zh(zh, "Trace", "调用链路追踪")
    };

    // 2. Loading skeleton state (1:1 Rust L1065-1105)
    if m.loading {
        if !rm { ui.request_animation_frame(); }
        let phase = frac_f32(elapsed_s / 1.4);
        let max_hdr_w = max(60.0, width_px - 108.0);
        let max_row_w = max(80.0, width_px - 34.0);
        var skel_rows = kui_ui::div(ui).w_full().p(16.0).flex_col().gap(10.0);
        var si: i64 = 0;
        while si < 6 {
            let rw = min(280.0 + (si % 4) * 70.0, max_row_w);
            skel_rows = skel_rows.child(kui::pro_skeleton_bar_shimmer(
                ui,
                rw,
                20.0,
                5.0,
                phase + si * 0.07,
            ));
            si += 1;
        }
        return kui_ui::div(ui)
            .id_u64(base)
            .role(kgpui::Role.Region)
            .aria_label(title_str)
            .w_full()
            .min_w_0()
            .rounded(12.0)
            .bg(card_bg)
            .border_1()
            .border_color(p.line)
            .shadow(tw_card_shadow(p.dark))
            .overflow_hidden()
            .flex_col()
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .px_pad(16.0)
                    .py_pad(12.0)
                    .border_b_1()
                    .border_color(p.line)
                    .flex_row()
                    .items_center()
                    .justify_between()
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(200.0, max_hdr_w), 16.0, 5.0, phase))
                    .child(kui::pro_skeleton_bar_shimmer(ui, 56.0, 20.0, 5.0, phase + 0.2)),
            )
            .child(skel_rows);
    }

    // 3. Empty state (1:1 Rust L1107-1149)
    if m.empty || m.spans.len == 0 {
        return kui_ui::div(ui)
            .id_u64(base)
            .role(kgpui::Role.Region)
            .aria_label(title_str)
            .w_full()
            .min_w_0()
            .rounded(12.0)
            .bg(card_bg)
            .border_1()
            .border_color(p.line)
            .shadow(tw_card_shadow(p.dark))
            .overflow_hidden()
            .flex_col()
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .px_pad(16.0)
                    .py_pad(12.0)
                    .border_b_1()
                    .border_color(p.line)
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .child(kui::pro_svg(ui, SPARK_SVG, 14.0, 14.0, p.blue))
                    .child(
                        kui_ui::text_el(ui, title_str)
                            .text_size(13.0)
                            .font_medium()
                            .text_color(p.strong)
                            .whitespace_nowrap(),
                    ),
            )
            .child(kui::pro_empty_state(
                ui,
                kui::ProIcon.Activity,
                tr_zh(zh, "No trace spans recorded", "暂无执行调用跨度"),
                tr_zh(
                    zh,
                    "Spans appear along the timeline as orchestrators invoke models, sub-agents, and tools.",
                    "智能体启动模型推理、子智能体与工具调用后，各阶段耗时条将沿时间轴展开。",
                ),
            ));
    }

    // 4. Process clicks, hover, and keyboard shortcuts before building the frame summary
    handle_interactions(m, ui, base);

    // 5. Compute dynamic trace summary & live animation clock
    let now_ms = effective_now_ms(m, elapsed_s, rm);
    let summary = compute_trace_summary_records(
        m.spans,
        now_ms,
        m.min_range_ms,
        m.mark_slowest,
        m.collapsed,
    );

    let is_live = summary.run_status == TraceSpanStatus.Running;
    if is_live && !rm {
        ui.request_animation_frame();
    }

    let task_subtitle: const u8[:] = if m.spans[0].has_input && m.spans[0].input.len > 0 {
        m.spans[0].input
    } else {
        m.spans[0].name
    };

    // 6. Header bar (Spark icon + title + task subtitle + sliding pill Cost/Tokens switch + status pill)
    let pulse_alpha: f32 = if rm {
        1.0
    } else {
        0.40 + 0.60 * (0.5 + 0.5 * cos((elapsed_s / 1.4) * TAU_F32))
    };

    let pill_bg = match summary.run_status {
        Running => p.accent_soft,
        Done => p.green_soft,
        Failed => p.red_soft,
    };
    let pill_fg = match summary.run_status {
        Running => p.blue,
        Done => p.green_ink,
        Failed => p.red_ink,
    };
    let pill_lbl = match summary.run_status {
        Running => tr_zh(zh, "Live", "实时"),
        Done => tr_zh(zh, "Done", "完成"),
        Failed => tr_zh(zh, "Failed", "失败"),
    };

    let sw_eid = mode_switch_eid(base);
    let cost_eid = mode_cost_eid(base);
    let tok_eid = mode_tokens_eid(base);
    let active_mode_eid = if m.tokens_mode { tok_eid } else { cost_eid };

    let metric_switch = kui_ui::div(ui)
        .id_u64(sw_eid)
        .role(kgpui::Role.Group)
        .aria_label(tr_zh(zh, "Span metric", "跨度指标"))
        .relative()
        .p(2.0)
        .flex_none()
        .rounded(7.0)
        .bg(p.chip)
        .flex_row()
        .items_center()
        .child(kui::pro_pill_indicator(ui, sw_eid, active_mode_eid, 5.0, card_bg, p.line, true))
        .child(
            kui_ui::div(ui)
                .id_u64(cost_eid)
                .role(kgpui::Role.Button)
                .aria_label(tr_zh(zh, "Cost", "费用"))
                .selected(!m.tokens_mode)
                .tab_index(0)
                .relative()
                .h(22.0)
                .px_pad(9.0)
                .rounded(5.0)
                .flex_row()
                .items_center()
                .justify_center()
                .focus_ring(p.focus)
                .cursor_pointer()
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Cost", "费用"))
                        .text_size(11.5)
                        .font_medium()
                        .text_color(if !m.tokens_mode { p.ink } else { p.text })
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(tok_eid)
                .role(kgpui::Role.Button)
                .aria_label(tr_zh(zh, "Tokens", "Token"))
                .selected(m.tokens_mode)
                .tab_index(0)
                .relative()
                .h(22.0)
                .px_pad(9.0)
                .rounded(5.0)
                .flex_row()
                .items_center()
                .justify_center()
                .focus_ring(p.focus)
                .cursor_pointer()
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Tokens", "Token"))
                        .text_size(11.5)
                        .font_medium()
                        .text_color(if m.tokens_mode { p.ink } else { p.text })
                        .whitespace_nowrap(),
                ),
        );

    var status_pill = kui_ui::div(ui)
        .id_u64(status_pill_eid(base))
        .role(kgpui::Role.Status)
        .h(20.0)
        .px_pad(7.0)
        .flex_none()
        .rounded(5.0)
        .bg(pill_bg)
        .flex_row()
        .items_center()
        .gap(5.0);
    if is_live {
        status_pill = status_pill.child(
            kui_ui::div(ui)
                .size(6.0)
                .flex_none()
                .rounded_full()
                .bg(pill_fg.opacity(pulse_alpha)),
        );
    } else if summary.run_status == TraceSpanStatus.Done {
        status_pill = status_pill.child(kui::pro_check_draw(
            ui,
            status_chk_eid(base),
            true,
            12.0,
            false,
            pill_fg,
        ));
    }
    status_pill = status_pill.child(kui::pro_swap_label(
        ui,
        status_lbl_eid(base),
        pill_lbl,
        12.0,
        pill_fg,
        true,
    ));

    let head_bar = kui_ui::div(ui)
        .w_full()
        .px_pad(if is_stack { 12.0 } else { 16.0 })
        .py_pad(if is_stack { 10.0 } else { 12.0 })
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(8.0)
        .child(kui::pro_svg(ui, SPARK_SVG, 14.0, 14.0, p.blue))
        .child(
            kui_ui::text_el(ui, title_str)
                .text_size(13.0)
                .font_medium()
                .text_color(p.strong)
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w(60.0)
                .child(
                    kui_ui::text_el(ui, task_subtitle)
                        .text_size(13.0)
                        .text_color(p.muted)
                        .truncate(),
                ),
        )
        .child(metric_switch)
        .child(status_pill);

    // 7. Summary stats strip (6x1 desktop, 3x2 mobile stack)
    let stats_strip = build_stats_strip(ui, base, summary, is_stack, zh, p);

    // 8. Timeline geometry — exact shared `track_w` for tick overlay AND every span row bar!
    let pad_l: f32 = 10.0;
    let pad_r: f32 = if is_stack { 12.0 } else { 16.0 };
    let col_gap: f32 = 14.0;
    let name_w: f32 = round(clamp(width_px * 0.35, 256.0, 282.0));
    let axis_ms: f32 = max(1000, summary.axis_range_ms);
    let step_ms: i64 = max(500, summary.axis_range_ms / 5);

    let layer_left: f32 = if is_stack { pad_l } else { pad_l + name_w + col_gap };
    let inner_w = max(40.0, width_px - 2.0);
    let est_track_w = max(40.0, inner_w - layer_left - pad_r);
    let meas_track = ui.bounds_of(tick_layer_eid(base)).size.width;
    let track_w: f32 = if same_vp && meas_track > 20.0 && abs(meas_track - est_track_w) < 6.0 {
        meas_track
    } else {
        est_track_w
    };
    if abs(track_w - m.measured_track_w) > 0.5 {
        m.measured_track_w = track_w;
        ui.request_animation_frame();
    }

    var tick_overlay = kui_ui::div(ui)
        .id_u64(tick_layer_eid(base))
        .absolute()
        .top(0.0)
        .left(layer_left)
        .right(pad_r)
        .overflow_hidden();
    if is_stack {
        tick_overlay = tick_overlay.h(30.0);
    } else {
        tick_overlay = tick_overlay.bottom(0.0);
    }

    var ti: i64 = 0;
    while ti < 5 {
        let t_ms = ti * step_ms;
        let frac = clamp(t_ms / axis_ms, 0.0, 0.98);
        let tick_x = frac * track_w;
        let tick_lbl = fmt_tick_ms(t_ms);
        tick_overlay = tick_overlay
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .top(0.0)
                    .bottom(0.0)
                    .left(tick_x)
                    .w(1.0)
                    .bg(if ti == 0 { p.line_strong } else { p.line_soft }),
            )
            .child(
                kui_ui::text_el(ui, tick_lbl)
                    .absolute()
                    .top(7.0)
                    .left(tick_x + 6.0)
                    .text_size(11.5)
                    .text_color(p.muted)
                    .whitespace_nowrap(),
            );
        ti += 1;
    }

    if is_live {
        let raw_now_frac = clamp(now_ms / axis_ms, 0.0, 0.995);
        let now_frac = clamp(
            kui::pro_spring_f32(ui, now_frac_eid(base), raw_now_frac, 0.24),
            0.0,
            0.995,
        );
        let now_x = now_frac * track_w;
        tick_overlay = tick_overlay
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .top(0.0)
                    .bottom(0.0)
                    .left(now_x)
                    .w(1.0)
                    .bg(p.blue.opacity(0.52)),
            )
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .top(27.5)
                    .left(now_x - 2.0)
                    .size(5.0)
                    .rounded_full()
                    .bg(p.blue)
                    .border_1()
                    .border_color(card_bg),
            );
    }

    var axis_header = kui_ui::div(ui)
        .w_full()
        .h(30.0)
        .pl(pad_l + 6.0)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .items_center();
    if !is_stack {
        axis_header = axis_header.child(
            kui_ui::text_el(ui, tr_zh(zh, "SPAN", "调用阶段"))
                .text_size(10.5)
                .font_medium()
                .text_color(p.muted)
                .whitespace_nowrap(),
        );
    }

    // 9. Build hierarchical span rows with `pro_fold` on branches & inspectors
    let sweep_phase = clamp(frac_f32(elapsed_s / 1.5), 0.0, 1.0);
    let glow_alpha: f32 = if rm {
        0.75
    } else {
        0.45 + 0.55 * (0.5 + 0.5 * sin((elapsed_s / 1.1) * TAU_F32))
    };
    let any_hov = kui::pro_spring_f32(
        ui,
        any_hov_eid(base),
        if m.has_hovered { 1.0 } else { 0.0 },
        0.20,
    );

    var vis_idx_map: i64[..24] = [];
    vis_idx_map.resize(summary.rows.len, -1);
    var v_cnt: i64 = 0;
    var vi: i64 = 0;
    while vi < summary.rows.len {
        if summary.rows[vi].visible {
            vis_idx_map[vi] = v_cnt;
            v_cnt += 1;
        }
        vi += 1;
    }

    var cursor: i64 = 0;
    let tree_col, _ = pack_trace_branches(
        ui,
        cursor,
        0,
        summary,
        vis_idx_map,
        base,
        m,
        any_hov,
        axis_ms,
        track_w,
        name_w,
        pad_l,
        pad_r,
        col_gap,
        is_stack,
        hide_detail,
        elapsed_s,
        sweep_phase,
        glow_alpha,
        zh,
        rm,
        p,
        card_bg,
    );

    let rows_col = kui_ui::div(ui)
        .relative()
        .w_full()
        .pt(4.0)
        .pb(6.0)
        .flex_col()
        .child(tree_col);

    let timeline_section = kui_ui::div(ui)
        .relative()
        .w_full()
        .flex_col()
        .child(tick_overlay)
        .child(axis_header)
        .child(rows_col);

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Region)
        .aria_label(title_str)
        .relative()
        .w_full()
        .min_w_0()
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line)
        .shadow(tw_card_shadow(p.dark))
        .overflow_hidden()
        .flex_col()
        .child(head_bar)
        .child(stats_strip)
        .child(timeline_section)
}

// Backwards-compatible alternate argument-order overload.
fn render(ui: kui_ui::Ui&, m: TraceWaterfall&) -> kui_ui::El {
    render(m, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: TraceWaterfall[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("trace-waterfall"); }
    var out: u8[..48] = [];
    format(out, "trace-waterfall-", slot);
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(TraceWaterfall {}); }
    let inst .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        inst = new(sid);
    }
    inst.render(ui)
}
