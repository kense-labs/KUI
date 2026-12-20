// AwaySummary — Inline "While you were away" thread catch-up card that folds into
// a quiet one-line thread divider, with NeedsYou/Failed/Done priority sorting,
// in-place Approve/Retry/View resolution, Show N more expansion, real interactive
// single-line Editor composer, rolling counts, check-draw & swap-label transitions,
// responsive narrow stacking, loading/empty states, keyboard nav, and bilingual EN/ZH.
// 1:1 source-level, visual, layout, motion, responsive, and interaction pure-K port of upstream KUI:
//   - registry/src/components/away_summary.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs (L1030-1038)

namespace kui_away_summary;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.text;
import engine.draw;
import engine.path;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.editor;
import primitives.clipboard;
import primitives.pro_icons;
import primitives.brand_mark;
import components.pro_chrome;

// --- Capacity Constants ---

const MAX_ITEMS: i64 = 32;
const MAX_REPLIES: i64 = 32;
const MAX_EVENTS: i64 = 32;

// --- SVG Artwork Constants (1:1 with away_summary.rs L25-26) ---

const FAILED_MARK_SVG: const u8[:] = "<circle cx=\"7\" cy=\"7\" r=\"6\" fill=\"currentColor\"></circle><path d=\"M7 4v3.4\" stroke=\"#ffffff\" stroke-width=\"1.5\" stroke-linecap=\"round\"></path><circle cx=\"7\" cy=\"9.8\" r=\"0.85\" fill=\"#ffffff\"></circle>";
const NEEDS_MARK_SVG: const u8[:] = "<circle cx=\"7\" cy=\"7\" r=\"5.25\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.5\"></circle><circle cx=\"7\" cy=\"7\" r=\"2.25\" fill=\"currentColor\"></circle>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:away_summary:slot0",  "demo:away_summary:slot1",
    "demo:away_summary:slot2",  "demo:away_summary:slot3",
    "demo:away_summary:slot4",  "demo:away_summary:slot5",
    "demo:away_summary:slot6",  "demo:away_summary:slot7",
    "demo:away_summary:slot8",  "demo:away_summary:slot9",
    "demo:away_summary:slot10", "demo:away_summary:slot11",
    "demo:away_summary:slot12", "demo:away_summary:slot13",
    "demo:away_summary:slot14", "demo:away_summary:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in away_summary.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "away-summary" })
}

fn measure_eid(base: u64) -> u64 { eid_key(base, "measure") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "empty") }
fn card_eid(base: u64) -> u64 { eid_key(base, "card") }
fn card_hdr_eid(base: u64) -> u64 { eid_key(base, "card-hdr") }
fn card_fold_eid(base: u64) -> u64 { eid_key(base, "card-fold") }
fn card_fold_phase_eid(base: u64) -> u64 { eid_key(base, "card-fold-phase") }
fn div_fold_eid(base: u64) -> u64 { eid_key(base, "div-fold") }
fn div_fold_phase_eid(base: u64) -> u64 { eid_key(base, "div-fold-phase") }
fn divider_open_btn_eid(base: u64) -> u64 { eid_key(base, "divider-open-btn") }
fn extra_rows_fold_eid(base: u64) -> u64 { eid_key(base, "extra-rows-fold") }
fn extra_rows_fold_phase_eid(base: u64) -> u64 { eid_key(base, "extra-rows-fold-phase") }
fn show_more_btn_eid(base: u64) -> u64 { eid_key(base, "show-more-btn") }
fn show_more_swap_eid(base: u64) -> u64 { eid_key(base, "show-more-swap") }
fn got_it_btn_eid(base: u64) -> u64 { eid_key(base, "got-it-btn") }
fn cnt_needs_eid(base: u64) -> u64 { eid_key(base, "cnt-needs") }
fn cnt_failed_eid(base: u64) -> u64 { eid_key(base, "cnt-failed") }
fn cnt_done_eid(base: u64) -> u64 { eid_key(base, "cnt-done") }
fn composer_eid(base: u64) -> u64 { eid_key(base, "composer") }
fn reply_editor_eid(base: u64) -> u64 { eid_key(base, "reply-editor") }
fn reply_editor_hit_eid(base: u64) -> u64 { eid_key(base, "reply-editor-hit") }
fn thread_send_btn_eid(base: u64) -> u64 { eid_key(base, "thread-send-btn") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "toast") }

fn row_eid(base: u64, item_id: const u8[:]) -> u64 {
    eid_key(base, str("row-", item_id))
}

fn done_chk_eid(base: u64, item_id: const u8[:]) -> u64 {
    eid_key(base, str("done-chk-", item_id))
}

fn det_swap_eid(base: u64, item_id: const u8[:]) -> u64 {
    eid_key(base, str("det-swap-", item_id))
}

fn act_btn_eid(base: u64, item_id: const u8[:]) -> u64 {
    eid_key(base, str("act-", item_id))
}

fn act_lbl_eid(base: u64, item_id: const u8[:]) -> u64 {
    eid_key(base, str("act-lbl-", item_id))
}

fn reply_bubble_eid(base: u64, reply_idx: i64) -> u64 {
    eid_key(base, str("reply-", reply_idx))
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

fn buf128(src: const u8[:]) -> u8[..128] {
    var out: u8[..128] = [];
    let n = utf8_clip(src, 128);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf160(src: const u8[:]) -> u8[..160] {
    var out: u8[..160] = [];
    let n = utf8_clip(src, 160);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf192(src: const u8[:]) -> u8[..192] {
    var out: u8[..192] = [];
    let n = utf8_clip(src, 192);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf256(src: const u8[:]) -> u8[..256] {
    var out: u8[..256] = [];
    let n = utf8_clip(src, 256);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn is_ascii_ws(ch: u8) -> bool {
    ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r'
}

fn trim_ws(src: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    var hi: i64 = src.len;
    while lo < hi && is_ascii_ws(src[lo]) { lo += 1; }
    while hi > lo && is_ascii_ws(src[hi - 1]) { hi -= 1; }
    src[lo..hi]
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

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

// --- Engine Style Helpers ---

fn el_self_start(el: kui_ui::El) -> kui_ui::El {
    el.ui.nodes[el.idx].style.align_self = kui_ui::Align.Start;
    el.ui.nodes[el.idx].style.has_align_self = true;
    el
}

fn el_items_baseline(el: kui_ui::El) -> kui_ui::El {
    el.ui.nodes[el.idx].style.align_items = kui_ui::Align.Baseline;
    el
}

fn away_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// --- Public Data Types, Constructors & Builders (1:1 Rust Parity) ---

// Status category of an `AwayItem` in `AwaySummary`.
enum AwayItemKind {
    NeedsYou,
    Failed,
    Done,
}

fn sort_rank(kind: AwayItemKind) -> i64 {
    match kind {
        NeedsYou => 0,
        Failed => 1,
        Done => 2,
    }
}

fn default_action_label(ui: const kui_ui::Ui&, kind: AwayItemKind) -> const u8[:] {
    match kind {
        NeedsYou => kui::tr(ui, "Approve", "批准"),
        Failed => kui::tr(ui, "Retry", "重试"),
        Done => kui::tr(ui, "View", "查看"),
    }
}

// Display format for the elapsed absence label in `AwaySummary`.
enum AwayTimeStyle {
    Duration,
    Clock,
}

// Single update row inside `AwaySummary`.
struct AwayItem {
    id: u8[..48] = [],
    title: u8[..128] = [],
    kind: AwayItemKind = AwayItemKind.Done,
    has_detail: bool = false,
    detail: u8[..192] = [],
    has_action: bool = false,
    action: u8[..48] = [],
    done_resolved_at: f64 = -1.0,
}

fn item_new(id: const u8[:], title: const u8[:], kind: AwayItemKind) -> AwayItem {
    AwayItem {
        id: buf48(id),
        title: buf128(title),
        kind: kind,
        has_detail: false,
        detail: [],
        has_action: false,
        action: [],
        done_resolved_at: -1.0,
    }
}

fn new(id: const u8[:], title: const u8[:], kind: AwayItemKind) -> AwayItem {
    item_new(id, title, kind)
}

fn with_detail(item: AwayItem, detail: const u8[:]) -> AwayItem {
    var out = item;
    out.has_detail = true;
    out.detail = buf192(detail);
    out
}

// Override the row's action button label (pass `""` to omit the button).
fn with_action(item: AwayItem, action: const u8[:]) -> AwayItem {
    var out = item;
    out.has_action = true;
    out.action = buf48(action);
    out
}

// Follow-up reply message appended via the thread composer with entrance slide/fade state.
struct AwayReply {
    message: u8[..256] = [],
    sent_at: f64 = -1.0,
    entrance: kui_ui::Slide = kui_ui::Slide {},
}

// Typed events emitted by `AwaySummary` (exact Rust variant names & payloads).
enum AwaySummaryEvent {
    ActionTriggered {
        id: u8[..48],
        kind: AwayItemKind,
    },
    Dismissed,
    CollapsedChanged {
        collapsed: bool,
    },
    ShowMoreToggled {
        show_all: bool,
    },
    ThreadReplySent {
        message: u8[..256],
    },
}

// --- Priority Sorting & Default Data (1:1 with away_summary.rs L134-158) ---

fn sort_items_by_priority(items: const AwayItem[:]) -> AwayItem[..32] {
    var out: AwayItem[..32] = [];
    var rank: i64 = 0;
    while rank < 3 {
        var idx: i64 = 0;
        while idx < items.len && out.len < MAX_ITEMS {
            if sort_rank(items[idx].kind) == rank {
                out.push(items[idx]);
            }
            idx += 1;
        }
        rank += 1;
    }
    out
}

fn default_away_items() -> AwayItem[..32] {
    var out: AwayItem[..32] = [];
    out.push(
        item_new("weekly-report", "Weekly report", AwayItemKind.NeedsYou)
            .with_detail("Waiting on: Approve send to 14 stakeholders?"),
    );
    out.push(
        item_new("billing-sync", "Billing sync", AwayItemKind.Failed)
            .with_detail("Failed: rate limit on Stripe live API (429)"),
    );
    out.push(
        item_new("ingest-pipeline", "Ingest pipeline", AwayItemKind.Done)
            .with_detail("Deployed to staging · 14/14 checks green"),
    );
    out.push(
        item_new("auth-refactor", "Auth refactor", AwayItemKind.Done)
            .with_detail("Opened PR #482 · session token rotation"),
    );
    out.push(
        item_new("usage-page", "Usage page", AwayItemKind.Done)
            .with_detail("Added per-seat CSV export"),
    );
    out.push(
        item_new("webhook-retries", "Webhook retries", AwayItemKind.Done)
            .with_detail("Configured exponential backoff & dead-letter queue"),
    );
    out.push(
        item_new("schema-docs", "Schema docs", AwayItemKind.Done)
            .with_detail("Published OpenAPI 3.1 billing spec"),
    );
    out.push(
        item_new("staging-smoke", "Staging smoke", AwayItemKind.Done)
            .with_detail("Passed 42 end-to-end verification checks"),
    );
    out
}

// --- Primary Component State ---

struct AwaySummary {
    id_buf: u8[..48] = [],
    away_duration: u8[..48] = [],
    away_since_clock: u8[..48] = [],
    time_style: AwayTimeStyle = AwayTimeStyle.Duration,
    items: AwayItem[..32] = [],
    limit: i64 = 5,
    show_all: bool = false,
    collapsed: bool = false,
    thread_chrome: bool = true,
    replies: AwayReply[..32] = [],
    reply_editor: kui::Editor = kui::Editor { id: 0, .. },
    editor_focused: bool = false,
    boot_at: f64 = -1.0,
    measured_width: f32 = 600.0,
    has_toast: bool = false,
    toast_msg: u8[..160] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    loading: bool = false,
    empty: bool = false,
    event_log: AwaySummaryEvent[..32] = [],
}

fn new(id: const u8[:] = "away-summary") -> AwaySummary {
    let base = root_eid(id);
    var ed = kui::editor_new("away-summary-editor", kui::InputMode.Single, "Reply to the agent…");
    ed.id = reply_editor_eid(base);
    AwaySummary {
        id_buf: buf48(id),
        away_duration: buf48("2h 14m"),
        away_since_clock: buf48("9:40"),
        time_style: AwayTimeStyle.Duration,
        items: sort_items_by_priority(default_away_items()),
        limit: 5,
        show_all: false,
        collapsed: false,
        thread_chrome: true,
        replies: [],
        reply_editor: ed,
        editor_focused: false,
        boot_at: kui_ui::now_secs(),
        measured_width: 600.0,
        has_toast: false,
        toast_msg: [],
        toast_timer: kui::ProToastTimer {},
        loading: false,
        empty: false,
        event_log: [],
    }
}

fn populate_default_away(aw: AwaySummary&) {
    aw = new("away-summary");
}

// --- Builders (1:1 with away_summary.rs L238-291) ---

fn with_since_duration(aw: AwaySummary, duration: const u8[:]) -> AwaySummary {
    var out = aw;
    out.away_duration = buf48(duration);
    out
}

fn with_since_clock(aw: AwaySummary, clock_label: const u8[:]) -> AwaySummary {
    var out = aw;
    out.away_since_clock = buf48(clock_label);
    out
}

fn with_time_style(aw: AwaySummary, style: AwayTimeStyle) -> AwaySummary {
    var out = aw;
    out.time_style = style;
    out
}

fn with_items(aw: AwaySummary, items: const AwayItem[:]) -> AwaySummary {
    var out = aw;
    out.items = sort_items_by_priority(items);
    out
}

fn with_limit(aw: AwaySummary, limit: i64) -> AwaySummary {
    var out = aw;
    out.limit = max(1, limit);
    out
}

fn with_collapsed(aw: AwaySummary, collapsed: bool) -> AwaySummary {
    var out = aw;
    out.collapsed = collapsed;
    out
}

fn with_thread_chrome(aw: AwaySummary, thread_chrome: bool) -> AwaySummary {
    var out = aw;
    out.thread_chrome = thread_chrome;
    out
}

fn with_loading(aw: AwaySummary, loading: bool) -> AwaySummary {
    var out = aw;
    out.loading = loading;
    out
}

fn with_empty(aw: AwaySummary, empty: bool) -> AwaySummary {
    var out = aw;
    out.empty = empty;
    out
}

// --- Queries & Mutators (1:1 with away_summary.rs L292-388) ---

fn id(aw: const AwaySummary&) -> const u8[:] {
    aw.id_buf
}

fn is_collapsed(aw: const AwaySummary&) -> bool {
    aw.collapsed
}

fn is_show_all(aw: const AwaySummary&) -> bool {
    aw.show_all
}

fn items(aw: const AwaySummary&) -> const AwayItem[:] {
    aw.items
}

fn replies(aw: const AwaySummary&) -> const AwayReply[:] {
    aw.replies
}

fn count_items(items: const AwayItem[:]) -> i64, i64, i64 {
    var needs: i64 = 0;
    var failed: i64 = 0;
    var done: i64 = 0;
    var idx: i64 = 0;
    while idx < items.len {
        match items[idx].kind {
            NeedsYou => { needs += 1; },
            Failed => { failed += 1; },
            Done => { done += 1; },
        }
        idx += 1;
    }
    return needs, failed, done;
}

fn counts(aw: const AwaySummary&) -> i64, i64, i64 {
    count_items(aw.items)
}

fn emit_event(aw: AwaySummary&, ev: AwaySummaryEvent) {
    if aw.event_log.len < MAX_EVENTS {
        aw.event_log.push(ev);
    } else {
        var idx: i64 = 1;
        while idx < aw.event_log.len {
            aw.event_log[idx - 1] = aw.event_log[idx];
            idx += 1;
        }
        aw.event_log[aw.event_log.len - 1] = ev;
    }
}

fn events(aw: const AwaySummary&) -> const AwaySummaryEvent[:] {
    aw.event_log
}

fn clear_events(aw: AwaySummary&) {
    aw.event_log.resize(0);
}

fn drain_events(aw: AwaySummary&) -> AwaySummaryEvent[..32] {
    let out = aw.event_log;
    aw.event_log.resize(0);
    out
}

fn set_loading(aw: AwaySummary&, loading: bool) {
    aw.loading = loading;
}

fn set_empty(aw: AwaySummary&, empty: bool) {
    aw.empty = empty;
}

fn trigger_toast(aw: AwaySummary&, msg: const u8[:]) {
    aw.has_toast = true;
    aw.toast_msg = buf160(msg);
    aw.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };
}

fn set_collapsed(aw: AwaySummary&, collapsed: bool, dismiss_event: bool = false) {
    if aw.collapsed == collapsed {
        return;
    }
    aw.collapsed = collapsed;
    if collapsed && dismiss_event {
        aw.emit_event(AwaySummaryEvent.Dismissed);
    }
    aw.emit_event(AwaySummaryEvent.CollapsedChanged { collapsed: collapsed });
}

fn toggle_show_more(aw: AwaySummary&) {
    aw.show_all = !aw.show_all;
    aw.emit_event(AwaySummaryEvent.ShowMoreToggled { show_all: aw.show_all });
}

fn find_item_by_id(items: const AwayItem[:], item_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < items.len {
        if bytes_eq(items[idx].id, item_id) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn trigger_action_lang(aw: AwaySummary&, item_id: const u8[:], zh: bool) {
    let idx = find_item_by_id(aw.items, item_id);
    if idx < 0 {
        return;
    }
    let prev_kind = aw.items[idx].kind;
    let now = kui_ui::now_secs();
    match prev_kind {
        NeedsYou => {
            aw.items[idx].kind = AwayItemKind.Done;
            aw.items[idx].has_detail = true;
            aw.items[idx].detail = buf192(if zh {
                "已批准 · 已发送给 14 位相关方"
            } else {
                "Approved · sent to 14 stakeholders"
            });
            aw.items[idx].has_action = false;
            aw.items[idx].action.resize(0);
            aw.items[idx].done_resolved_at = now;
            aw.trigger_toast(if zh {
                "已批准发送周报"
            } else {
                "Approved weekly report"
            });
        },
        Failed => {
            aw.items[idx].kind = AwayItemKind.Done;
            aw.items[idx].has_detail = true;
            aw.items[idx].detail = buf192(if zh {
                "重试成功 · 已同步 128 笔账单"
            } else {
                "Retried · synced 128 Stripe invoices"
            });
            aw.items[idx].has_action = false;
            aw.items[idx].action.resize(0);
            aw.items[idx].done_resolved_at = now;
            aw.trigger_toast(if zh {
                "账单同步已重试成功"
            } else {
                "Retried billing sync · succeeded"
            });
        },
        Done => {
            var msg_buf: u8[..160] = [];
            let prefix: const u8[:] = if zh { "已打开" } else { "Opened" };
            msg_buf.append(prefix);
            msg_buf.append(": ");
            let rem = 160 - msg_buf.len;
            let clip_n = utf8_clip(aw.items[idx].title, rem);
            if clip_n > 0 {
                msg_buf.append(aw.items[idx].title[0..clip_n]);
            }
            aw.trigger_toast(msg_buf);
        },
    }
    aw.emit_event(AwaySummaryEvent.ActionTriggered {
        id: buf48(item_id),
        kind: prev_kind,
    });
}

fn trigger_action(aw: AwaySummary&, item_id: const u8[:]) {
    let zh = kui::ui_language() == kui::UiLanguage.Chinese;
    trigger_action_lang(aw, item_id, zh);
}

fn push_reply(aw: AwaySummary&, raw: const u8[:], rm: bool = false) {
    let trimmed = trim_ws(raw);
    if trimmed.len == 0 {
        return;
    }
    let msg_buf = buf256(trimmed);
    var sl = kui_ui::slide_new(10.0);
    sl.duration(0.0, 0.24, rm);
    let entry = AwayReply {
        message: msg_buf,
        sent_at: if rm { -1.0 } else { kui_ui::now_secs() },
        entrance: sl,
    };
    if aw.replies.len < MAX_REPLIES {
        aw.replies.push(entry);
    } else {
        var idx: i64 = 1;
        while idx < aw.replies.len {
            aw.replies[idx - 1] = aw.replies[idx];
            idx += 1;
        }
        aw.replies[aw.replies.len - 1] = entry;
    }
    aw.emit_event(AwaySummaryEvent.ThreadReplySent { message: msg_buf });
}

// --- Localization Lookups (1:1 with away_summary.rs L470-511) ---

fn localize_title(title: const u8[:], zh: bool) -> const u8[:] {
    if !zh { return title; }
    if bytes_eq(title, "Weekly report") { return "每周运营简报"; }
    if bytes_eq(title, "Billing sync") { return "Stripe 账单同步"; }
    if bytes_eq(title, "Ingest pipeline") { return "数据采集流水线"; }
    if bytes_eq(title, "Auth refactor") { return "鉴权令牌重构"; }
    if bytes_eq(title, "Usage page") { return "用量统计页"; }
    if bytes_eq(title, "Webhook retries") { return "Webhook 自动重试"; }
    if bytes_eq(title, "Schema docs") { return "接口 Schema 文档"; }
    if bytes_eq(title, "Staging smoke") { return "预发环境冒烟测试"; }
    title
}

fn localize_detail(detail: const u8[:], zh: bool) -> const u8[:] {
    if !zh { return detail; }
    if bytes_eq(detail, "Waiting on: Approve send to 14 stakeholders?") {
        return "等待确认：是否向 14 位干系人发送周报？";
    }
    if bytes_eq(detail, "Failed: rate limit on Stripe live API (429)") {
        return "失败：触发 Stripe 接口限流 (429)";
    }
    if bytes_eq(detail, "Deployed to staging · 14/14 checks green") {
        return "已部署至预发环境 · 14/14 项检查通过";
    }
    if bytes_eq(detail, "Opened PR #482 · session token rotation") {
        return "已提交 PR #482 · 会话令牌自动轮换";
    }
    if bytes_eq(detail, "Added per-seat CSV export") {
        return "新增按席位 CSV 导出能力";
    }
    detail
}

// --- Focus & Interaction Helpers ---

fn item_shows_action(item: const AwayItem&) -> bool {
    if item.has_action {
        return item.action.len > 0;
    }
    true
}

fn is_away_focus(ui: const kui_ui::Ui&, items: const AwayItem[:], base: u64) -> bool {
    let foc = ui.focused_eid;
    if foc == 0 { return false; }
    if foc == base
        || foc == divider_open_btn_eid(base)
        || foc == show_more_btn_eid(base)
        || foc == got_it_btn_eid(base)
        || foc == thread_send_btn_eid(base)
    {
        return true;
    }
    var idx: i64 = 0;
    while idx < items.len {
        if foc == act_btn_eid(base, items[idx].id) {
            return true;
        }
        idx += 1;
    }
    false
}

fn btn_activated(ui: const kui_ui::Ui&, eid: u64, key_activate: bool) -> bool {
    ui.was_clicked(eid) || (key_activate && ui.is_focused(eid))
}

fn find_clicked_action_item(
    ui: const kui_ui::Ui&,
    items: const AwayItem[:],
    vis_count: i64,
    base: u64,
    key_activate: bool,
) -> i64 {
    var idx: i64 = 0;
    let lim = min(items.len, vis_count);
    while idx < lim {
        if item_shows_action(items[idx]) {
            if btn_activated(ui, act_btn_eid(base, items[idx].id), key_activate) {
                return idx;
            }
        }
        idx += 1;
    }
    -1
}

fn update_interactions(aw: AwaySummary&, ui: kui_ui::Ui&, base: u64, zh: bool, rm: bool) {
    let ed_id = reply_editor_eid(base);
    if aw.reply_editor.id != ed_id {
        aw.reply_editor.id = ed_id;
    }
    aw.reply_editor.mode = kui::InputMode.Single;
    aw.reply_editor.disabled = false;

    // Clicking anywhere on the composer input area focuses the real single-line Editor.
    if aw.thread_chrome {
        let hit_id = reply_editor_hit_eid(base);
        let comp_id = composer_eid(base);
        let send_id = thread_send_btn_eid(base);
        if ui.was_clicked(hit_id)
            || ui.is_pressed(hit_id)
            || (ui.was_clicked(comp_id) && !ui.was_clicked(send_id))
        {
            ui.set_focus(ed_id, false);
        }
    }

    let ed_focused = aw.thread_chrome && ui.is_focused(ed_id);
    aw.editor_focused = ed_focused;

    // Scan keyboard events for Escape, Return/Enter, and Space.
    var has_escape = false;
    var has_return = false;
    var has_space = false;
    var ki: i64 = 0;
    while ki < ui.events.len {
        let ev = ui.events[ki];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kname = ui.event_key_name(ev);
            if kname == "Escape" {
                has_escape = true;
            } else if kname == "Return" || kname == "Enter" {
                has_return = true;
            } else if kname == "Space" || kname == " " {
                has_space = true;
            }
        }
        ki += 1;
    }
    let key_activate = has_return || has_space;

    var consumed_key = false;
    if ed_focused {
        let ed_ev = kui::edit_input(aw.reply_editor, ui, false, false);
        if has_escape || ed_ev == kui::EditEvent.Cancelled {
            // Escape inside the editor blurs the editor without collapsing the summary card.
            ui.set_focus(base, false);
            aw.editor_focused = false;
            consumed_key = true;
        } else if ed_ev == kui::EditEvent.Submitted || has_return {
            let draft = trim_ws(kui::text_value(aw.reply_editor));
            if draft.len > 0 {
                let msg_copy = buf256(draft);
                kui::set_text(aw.reply_editor, "");
                aw.push_reply(msg_copy, rm);
            }
            consumed_key = true;
        }
    } else if has_escape && !aw.collapsed && is_away_focus(ui, aw.items, base) {
        aw.set_collapsed(true, true);
        consumed_key = true;
    }

    if !consumed_key {
        if aw.collapsed {
            if btn_activated(ui, divider_open_btn_eid(base), key_activate) {
                aw.set_collapsed(false, false);
            }
        } else {
            let vis_limit = max(1, aw.limit);
            let vis_count = if aw.show_all { aw.items.len } else { min(aw.items.len, vis_limit) };

            if btn_activated(ui, got_it_btn_eid(base), key_activate) {
                aw.set_collapsed(true, true);
            } else if aw.items.len > vis_limit && btn_activated(ui, show_more_btn_eid(base), key_activate) {
                aw.toggle_show_more();
            } else {
                let act_idx = find_clicked_action_item(ui, aw.items, vis_count, base, key_activate);
                if act_idx >= 0 {
                    let target_id = aw.items[act_idx].id;
                    trigger_action_lang(aw, target_id, zh);
                }
            }
        }

        if aw.thread_chrome && btn_activated(ui, thread_send_btn_eid(base), key_activate) {
            let draft = trim_ws(kui::text_value(aw.reply_editor));
            if draft.len > 0 {
                let msg_copy = buf256(draft);
                kui::set_text(aw.reply_editor, "");
                aw.push_reply(msg_copy, rm);
            }
        }
    }
}

// --- Animation Activity Helpers (`const T[:]` + `while`) ---

fn any_done_clock_active(items: const AwayItem[:], now: f64) -> bool {
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx].kind == AwayItemKind.Done && items[idx].done_resolved_at >= 0.0 {
            let age = (now - items[idx].done_resolved_at) as f32;
            if age >= 0.0 && age < 0.28 {
                return true;
            }
        }
        idx += 1;
    }
    false
}

fn any_reply_animating(replies: const AwayReply[:], now: f64) -> bool {
    var idx: i64 = 0;
    while idx < replies.len {
        let _, _, sl_active = replies[idx].entrance.sample(now);
        let clk_active = replies[idx].sent_at >= 0.0 && ((now - replies[idx].sent_at) as f32) < 0.22;
        if sl_active || clk_active {
            return true;
        }
        idx += 1;
    }
    false
}

// --- Tactile Button, Rolling Counter & Sub-Element Builders ---

fn away_rolling_int(
    ui: kui_ui::Ui&,
    eid: u64,
    val: i64,
    size_px: f32,
    col: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, val);
    let rounded_i: i64 = floor(shown + 0.5) as i64;
    var num_buf: u8[..24] = [];
    num_buf.append(str(rounded_i));
    kui_ui::text_el(ui, num_buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .font_medium()
        .text_color(col)
        .whitespace_nowrap()
}

fn away_tactile_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    radius: f32,
    rest_bg: kgpui::Hsla,
    hover_bg: kgpui::Hsla,
    rest_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    content: kui_ui::El,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let face_bg = kui::pro_mix_color(rest_bg, hover_bg, hov);
    let face_bdr = kui::pro_mix_color(rest_border, hover_border, hov);
    let ix: f32 = if rm { 0.0 } else { min(1.8, 1.1 * down) };
    let iy: f32 = if rm { 0.0 } else { min(1.3, 0.7 * down) };
    let face_rad = max(2.0, radius - iy * 0.5);

    var wrap = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .relative()
        .flex_none()
        .rounded(radius)
        .cursor_pointer()
        .focus_ring(p.focus);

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

fn away_got_it_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let face_bg = kui::pro_mix_color(kgpui::transparent_black(), p.hover, hov);
    let fg_c = kui::pro_mix_color(p.text, p.ink, hov * 0.85);
    let inset: f32 = if rm { 0.0 } else { 1.0 * down };
    let icon_sz: f32 = 13.0 * (1.0 - (if rm { 0.0 } else { 0.05 * down }));

    var wrap = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .relative()
        .h(28.0)
        .px_pad(9.0)
        .flex_none()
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
                .rounded(max(4.0, 7.0 - inset * 0.5))
                .bg(face_bg),
        );
    }

    wrap.child(
        kui_ui::div(ui)
            .relative()
            .top(if rm { 0.0 } else { 0.5 * down })
            .flex_row()
            .items_center()
            .justify_center()
            .gap(5.0)
            .child(kui::pro_icon(ui, kui::ProIcon.Check, icon_sz, fg_c))
            .child(
                kui_ui::text_el(ui, label)
                    .text_size(12.5)
                    .font_medium()
                    .text_color(fg_c)
                    .whitespace_nowrap(),
            ),
    )
}

// --- Loading & Empty Views (1:1 with away_summary.rs L623-668) ---

fn build_loading_view(
    ui: kui_ui::Ui&,
    base: u64,
    a11y_label: const u8[:],
    measured_width: f32,
    elapsed: f32,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    if !rm {
        ui.request_animation_frame();
    }
    let phase = if rm { 0.5 } else { frac_f32(elapsed * 0.5) };
    let avail = max(120.0, min(600.0, measured_width) - 28.0);
    let card = kui_ui::div(ui)
        .id_u64(loading_eid(base))
        .w_full()
        .max_w(600.0)
        .p(14.0)
        .rounded(12.0)
        .bg(p.card)
        .border_1()
        .border_color(p.line)
        .shadow(away_card_shadow(p.dark))
        .flex_col()
        .gap(10.0)
        .child(kui::pro_skeleton_bar_shimmer(ui, min(220.0, avail), 16.0, 5.0, phase))
        .child(kui::pro_skeleton_bar_shimmer(ui, min(540.0, avail), 44.0, 7.0, phase))
        .child(kui::pro_skeleton_bar_shimmer(ui, min(540.0, avail), 44.0, 7.0, phase));

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Region)
        .aria_label(a11y_label)
        .busy(true)
        .w_full()
        .py_pad(24.0)
        .px_pad(16.0)
        .flex_row()
        .justify_center()
        .child(card)
}

fn build_empty_view(
    ui: kui_ui::Ui&,
    base: u64,
    a11y_label: const u8[:],
    p: kui::ProPalette,
) -> kui_ui::El {
    let empty_box = kui_ui::div(ui)
        .id_u64(empty_eid(base))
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
                .child(kui::pro_icon(ui, kui::ProIcon.Clock, 18.0, p.muted)),
        )
        .child(
            kui_ui::text_el(
                ui,
                kui::tr(ui, "Nothing happened while you were away", "离线期间暂无新动态"),
            )
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink),
        )
        .child(
            kui_ui::text_el(
                ui,
                kui::tr(
                    ui,
                    "Completed tasks, retries, and questions waiting on you will appear inline here.",
                    "当你离开会话时，智能体完成的任务、失败重试与待确认事项将汇总于此。",
                ),
            )
                .max_w(320.0)
                .text_size(13.0)
                .line_height(19.0)
                .text_color(p.muted)
                .text_center(),
        );

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Region)
        .aria_label(a11y_label)
        .w_full()
        .child(empty_box)
}

// --- Row & Reply Builders (`libtcc -O2` safe: dynamic slices + `while` loops) ---

fn render_item_row(
    ui: kui_ui::Ui&,
    base: u64,
    item: const AwayItem&,
    halo_alpha: f32,
    now: f64,
    rm: bool,
    zh: bool,
    card_bg: kgpui::Hsla,
    row_hover: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let done_draw: bool = if item.kind != AwayItemKind.Done {
        false
    } else if rm || item.done_resolved_at < 0.0 {
        true
    } else {
        let age = max(0.0, (now - item.done_resolved_at) as f32);
        age > 0.012
    };

    var mark_el = kui_ui::div(ui);
    match item.kind {
        NeedsYou => {
            var m = kui_ui::div(ui)
                .relative()
                .size(14.0)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center();
            if halo_alpha > 0.01 {
                m = m.child(
                    kui_ui::div(ui)
                        .absolute()
                        .top(-2.0)
                        .left(-2.0)
                        .right(-2.0)
                        .bottom(-2.0)
                        .rounded_full()
                        .bg(p.amber.opacity(halo_alpha * 0.28)),
                );
            }
            mark_el = m.child(kui::pro_svg(ui, NEEDS_MARK_SVG, 14.0, 14.0, p.amber));
        },
        Failed => {
            mark_el = kui::pro_svg(ui, FAILED_MARK_SVG, 14.0, 14.0, p.red);
        },
        Done => {
            mark_el = kui::pro_check_draw(
                ui,
                done_chk_eid(base, item.id),
                done_draw,
                14.0,
                true,
                p.blue,
            );
        },
    }

    let title_str = localize_title(item.title, zh);
    let has_detail = item.has_detail;
    let is_needs = item.kind == AwayItemKind.NeedsYou;

    var mark_slot = kui_ui::div(ui).flex_none().child(mark_el);
    if has_detail {
        mark_slot = el_self_start(mark_slot).mt(9.0);
    }

    var text_col = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_col()
        .child(
            kui_ui::text_el(ui, title_str)
                .text_size(13.0)
                .font_medium()
                .line_height(20.0)
                .text_color(p.ink)
                .truncate(),
        );

    if has_detail {
        let det_str = localize_detail(item.detail, zh);
        text_col = text_col.child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .h(16.0)
                .overflow_hidden()
                .flex_row()
                .items_center()
                .child(kui::pro_swap_label(
                    ui,
                    det_swap_eid(base, item.id),
                    det_str,
                    12.0,
                    p.muted,
                    false,
                )),
        );
    }

    let r_eid = row_eid(base, item.id);
    let row_is_hov = ui.is_hovered(r_eid)
        || (item_shows_action(item) && ui.is_hovered(act_btn_eid(base, item.id)));
    let row_hov_t = kui::pro_snappy(ui, eid_key(r_eid, "rhov"), row_is_hov);
    let row_bg = kui::pro_mix_color(kgpui::transparent_black(), row_hover, row_hov_t);

    var row = kui_ui::div(ui)
        .id_u64(r_eid)
        .w_full()
        .h(48.0)
        .pl(10.0)
        .pr(8.0)
        .rounded(8.0)
        .bg(row_bg)
        .flex_row()
        .items_center()
        .gap(10.0)
        .child(mark_slot)
        .child(text_col);

    if item_shows_action(item) {
        let act_lbl: const u8[:] = if item.has_action {
            item.action
        } else {
            default_action_label(ui, item.kind)
        };
        var aria_buf: u8[..192] = [];
        aria_buf.append(act_lbl);
        aria_buf.append(": ");
        let rem = 192 - aria_buf.len;
        let tn = utf8_clip(title_str, rem);
        if tn > 0 { aria_buf.append(title_str[0..tn]); }

        let act_inner = kui_ui::div(ui)
            .min_w(58.0)
            .h(26.0)
            .px_pad(10.0)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui::pro_swap_label(
                ui,
                act_lbl_eid(base, item.id),
                act_lbl,
                12.0,
                if is_needs { p.ink } else { p.text },
                true,
            ));

        let rest_bg = if is_needs { card_bg } else { kgpui::transparent_black() };
        let rest_bdr = if is_needs { p.line_strong } else { kgpui::transparent_black() };
        let hov_bdr = if is_needs { p.line_strong } else { kgpui::transparent_black() };
        row = row.child(away_tactile_btn(
            ui,
            act_btn_eid(base, item.id),
            aria_buf,
            6.0,
            rest_bg,
            p.chip,
            rest_bdr,
            hov_bdr,
            act_inner,
            rm,
            p,
        ));
    }

    row
}

fn build_rows_col(
    ui: kui_ui::Ui&,
    base: u64,
    items: const AwayItem[:],
    start_idx: i64,
    end_idx: i64,
    halo_alpha: f32,
    now: f64,
    rm: bool,
    zh: bool,
    card_bg: kgpui::Hsla,
    row_hover: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var col = kui_ui::div(ui).w_full().flex_col();
    var idx = max(0, start_idx);
    let stop = min(items.len, end_idx);
    while idx < stop {
        col = col.child(render_item_row(
            ui,
            base,
            items[idx],
            halo_alpha,
            now,
            rm,
            zh,
            card_bg,
            row_hover,
            p,
        ));
        idx += 1;
    }
    col
}

fn build_reply_bubbles(
    ui: kui_ui::Ui&,
    base: u64,
    replies: const AwayReply[:],
    measured_width: f32,
    user_bubble_bg: kgpui::Hsla,
    now: f64,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var col = kui_ui::div(ui).w_full().flex_col().gap(14.0);
    let bubble_max_w = max(120.0, measured_width * 0.88);
    var idx: i64 = 0;
    while idx < replies.len {
        let rep .= replies[idx];
        var dy: f32 = 0.0;
        var alpha: f32 = 1.0;
        if !rm {
            let y, _, _ = rep.entrance.sample(now);
            dy = y;
            if rep.sent_at >= 0.0 {
                let age = max(0.0, (now - rep.sent_at) as f32);
                if age < 0.22 {
                    alpha = 0.25 + 0.75 * kui::pro_ease(kui_ui::clamp01(age / 0.22));
                }
            }
        }
        col = col.child(
            kui_ui::div(ui)
                .id_u64(reply_bubble_eid(base, idx))
                .w_full()
                .relative()
                .top(dy)
                .opacity(alpha)
                .flex_row()
                .justify_end()
                .child(
                    kui_ui::div(ui)
                        .min_w_0()
                        .max_w(bubble_max_w)
                        .px_pad(14.0)
                        .py_pad(8.0)
                        .rounded(16.0)
                        .bg(user_bubble_bg)
                        .child(
                            kui_ui::text_el(ui, rep.message)
                                .text_size(13.0)
                                .line_height(20.0)
                                .text_color(p.ink),
                        ),
                ),
        );
        idx += 1;
    }
    col
}

fn build_counts_row(
    ui: kui_ui::Ui&,
    base: u64,
    needs_n: i64,
    failed_n: i64,
    done_n: i64,
    p: kui::ProPalette,
) -> kui_ui::El {
    var row = kui_ui::div(ui)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(6.0);
    var pushed_any = false;

    if needs_n > 0 {
        pushed_any = true;
        row = row.child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(kui_ui::div(ui).size(6.0).rounded_full().bg(p.amber))
                .child(away_rolling_int(ui, cnt_needs_eid(base), needs_n, 12.0, p.ink))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "needs you", "待确认"))
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        );
    }

    if failed_n > 0 {
        if pushed_any {
            row = row.child(
                kui_ui::text_el(ui, "·")
                    .text_size(12.0)
                    .text_color(p.faint)
                    .whitespace_nowrap(),
            );
        }
        pushed_any = true;
        row = row.child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(kui_ui::div(ui).size(6.0).rounded_full().bg(p.red))
                .child(away_rolling_int(ui, cnt_failed_eid(base), failed_n, 12.0, p.ink))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "failed", "失败"))
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        );
    }

    if done_n > 0 {
        if pushed_any {
            row = row.child(
                kui_ui::text_el(ui, "·")
                    .text_size(12.0)
                    .text_color(p.faint)
                    .whitespace_nowrap(),
            );
        }
        row = row.child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(kui_ui::div(ui).size(6.0).rounded_full().bg(p.blue))
                .child(away_rolling_int(ui, cnt_done_eid(base), done_n, 12.0, p.ink))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "done", "已完成"))
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        );
    }

    row
}

fn build_composer(
    ui: kui_ui::Ui&,
    base: u64,
    aw: const AwaySummary&,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let composer_bg = if p.dark { kui_ui::rgb(0x19191b) } else { kui_ui::rgb(0xffffff) };
    let ph_str = kui::tr(ui, "Reply to the agent…", "回复智能体…");
    let send_lbl = kui::tr(ui, "Send reply", "发送回复");
    let send_eid = thread_send_btn_eid(base);
    let send_hov = kui::pro_snappy(ui, eid_key(send_eid, "hov"), ui.is_hovered(send_eid));
    let send_down = kui::pro_snappy(ui, eid_key(send_eid, "prs"), ui.control_pressed(send_eid));
    let send_bg = kui::pro_mix_color(
        p.primary,
        kui::pro_mix_color(p.primary, p.on_primary, 0.14),
        send_hov,
    );
    let send_inset: f32 = if rm { 0.0 } else { 1.4 * send_down };
    let arrow_sz: f32 = 14.0 * (1.0 - (if rm { 0.0 } else { 0.08 * send_down }));

    let send_btn = kui_ui::div(ui)
        .id_u64(send_eid)
        .role(kgpui::Role.Button)
        .aria_label(send_lbl)
        .tab_index(0)
        .size(28.0)
        .flex_none()
        .relative()
        .rounded_full()
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(send_inset)
                .left(send_inset)
                .right(send_inset)
                .bottom(send_inset)
                .rounded_full()
                .bg(send_bg),
        )
        .child(
            kui_ui::div(ui)
                .relative()
                .child(kui::pro_icon(ui, kui::ProIcon.ArrowUp, arrow_sz, p.on_primary)),
        );

    let input_slot = kui_ui::div(ui)
        .id_u64(reply_editor_hit_eid(base))
        .flex_1()
        .min_w_0()
        .h_full()
        .flex_row()
        .items_center()
        .cursor_text()
        .child(kui::input_line(
            ui,
            aw.reply_editor,
            ph_str,
            13.0,
            22.0,
            p.ink,
            p.faint,
            p.accent_soft,
        ));

    kui_ui::div(ui)
        .id_u64(composer_eid(base))
        .w_full()
        .h(46.0)
        .pl(14.0)
        .pr(9.0)
        .rounded(14.0)
        .bg(composer_bg)
        .border_1()
        .border_color(if ui.is_focus_visible(aw.reply_editor.id) { p.focus } else { p.line_strong })
        .shadow(away_card_shadow(p.dark))
        .flex_row()
        .items_center()
        .gap(10.0)
        .child(input_slot)
        .child(send_btn)
}

fn build_divider_el(
    ui: kui_ui::Ui&,
    base: u64,
    when_txt: const u8[:],
    total_n: i64,
    needs_n: i64,
    failed_n: i64,
    measured_width: f32,
    zh: bool,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let divider_dot_c = if needs_n > 0 {
        p.amber
    } else if failed_n > 0 {
        p.red
    } else {
        p.blue
    };
    var div_txt: u8[..128] = [];
    if zh {
        if needs_n > 0 {
            div_txt.append(str("离开 ", when_txt, " · ", total_n, " 项动态，", needs_n, " 项待你处理"));
        } else {
            div_txt.append(str("离开 ", when_txt, " · ", total_n, " 项动态"));
        }
    } else if needs_n > 0 {
        div_txt.append(str("You were away ", when_txt, " · ", total_n, " updates, ", needs_n, " needs you"));
    } else {
        div_txt.append(str("You were away ", when_txt, " · ", total_n, " updates"));
    }

    let divider_pill_max_w = max(180.0, measured_width - 36.0);
    let divider_inner = kui_ui::div(ui)
        .h(28.0)
        .max_w(divider_pill_max_w)
        .pl(10.0)
        .pr(8.0)
        .flex_row()
        .items_center()
        .gap(6.0)
        .child(kui_ui::div(ui).size(6.0).flex_none().rounded_full().bg(divider_dot_c))
        .child(
            kui_ui::text_el(ui, div_txt)
                .min_w_0()
                .text_size(12.0)
                .text_color(p.muted)
                .truncate(),
        )
        .child(kui::pro_icon(ui, kui::ProIcon.ChevronDown, 12.0, p.faint));

    let divider_btn = away_tactile_btn(
        ui,
        divider_open_btn_eid(base),
        div_txt,
        999.0,
        kgpui::transparent_black(),
        p.chip,
        kgpui::transparent_black(),
        kgpui::transparent_black(),
        divider_inner,
        rm,
        p,
    );

    kui_ui::div(ui)
        .w_full()
        .py_pad(2.0)
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(kui_ui::div(ui).flex_1().h(1.0).bg(p.line_strong))
        .child(divider_btn)
        .child(kui_ui::div(ui).flex_1().h(1.0).bg(p.line_strong))
}

fn build_expanded_card(
    ui: kui_ui::Ui&,
    base: u64,
    aw: const AwaySummary&,
    when_txt: const u8[:],
    needs_n: i64,
    failed_n: i64,
    done_n: i64,
    halo_alpha: f32,
    narrow: bool,
    now: f64,
    rm: bool,
    zh: bool,
    card_bg: kgpui::Hsla,
    row_hover: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let total_n = aw.items.len;
    let vis_limit = max(1, aw.limit);
    let primary_count = min(total_n, vis_limit);
    let extra_len = max(0, total_n - vis_limit);

    let title_row = el_items_baseline(
        kui_ui::div(ui)
            .flex_row()
            .flex_wrap()
            .gap(7.0)
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "While you were away", "你离开期间的进展"))
                    .text_size(13.0)
                    .font_medium()
                    .text_color(p.strong)
                    .whitespace_nowrap(),
            )
            .child(
                kui_ui::text_el(ui, when_txt)
                    .text_size(12.5)
                    .text_color(p.muted)
                    .whitespace_nowrap(),
            ),
    );

    let counts_row = build_counts_row(ui, base, needs_n, failed_n, done_n, p);

    var card_hdr = kui_ui::div(ui)
        .id_u64(card_hdr_eid(base))
        .w_full()
        .px_pad(14.0)
        .py_pad(10.0)
        .border_b_1()
        .border_color(p.line);
    if narrow {
        card_hdr = card_hdr.flex_col().items_start().gap(4.0);
    } else {
        card_hdr = card_hdr.flex_row().items_center().justify_between().gap(12.0);
    }
    card_hdr = card_hdr.child(title_row).child(counts_row);

    let primary_rows = build_rows_col(
        ui,
        base,
        aw.items,
        0,
        primary_count,
        halo_alpha,
        now,
        rm,
        zh,
        card_bg,
        row_hover,
        p,
    );

    var rows_body = kui_ui::div(ui)
        .w_full()
        .p(4.0)
        .flex_col()
        .child(primary_rows);

    if extra_len > 0 {
        let extra_amt = kui::pro_phase(
            ui,
            extra_rows_fold_phase_eid(base),
            aw.show_all,
            0.24,
            0.24,
        );
        if aw.show_all || extra_amt > 0.002 {
            let extra_rows = build_rows_col(
                ui,
                base,
                aw.items,
                primary_count,
                total_n,
                halo_alpha,
                now,
                rm,
                zh,
                card_bg,
                row_hover,
                p,
            );
            rows_body = rows_body.child(kui::pro_fold(
                ui,
                extra_rows_fold_eid(base),
                extra_amt,
                extra_len * 48.0,
                extra_rows,
            ));
        }
    }

    var left_ftr = kui_ui::div(ui);
    if extra_len > 0 {
        var more_lbl: u8[..48] = [];
        if aw.show_all {
            more_lbl.append(kui::tr(ui, "Show less", "收起"));
        } else if zh {
            more_lbl.append(str("展开其余 ", extra_len, " 项"));
        } else {
            more_lbl.append(str("Show ", extra_len, " more"));
        }
        let more_inner = kui_ui::div(ui)
            .h(28.0)
            .px_pad(8.0)
            .flex_row()
            .items_center()
            .gap(4.0)
            .child(kui::pro_swap_label(
                ui,
                show_more_swap_eid(base),
                more_lbl,
                12.0,
                p.text,
                true,
            ))
            .child(kui::pro_icon(
                ui,
                if aw.show_all { kui::ProIcon.ChevronUp } else { kui::ProIcon.ChevronDown },
                12.0,
                p.faint,
            ));
        left_ftr = away_tactile_btn(
            ui,
            show_more_btn_eid(base),
            more_lbl,
            6.0,
            kgpui::transparent_black(),
            p.chip,
            kgpui::transparent_black(),
            kgpui::transparent_black(),
            more_inner,
            rm,
            p,
        );
    }

    let got_it_btn = away_got_it_btn(
        ui,
        got_it_btn_eid(base),
        kui::tr(ui, "Got it", "知道了"),
        rm,
        p,
    );

    let card_ftr = kui_ui::div(ui)
        .w_full()
        .px_pad(6.0)
        .py_pad(5.0)
        .border_t_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .justify_between()
        .child(left_ftr)
        .child(got_it_btn);

    kui_ui::div(ui)
        .id_u64(card_eid(base))
        .w_full()
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line)
        .shadow(away_card_shadow(p.dark))
        .flex_col()
        .child(card_hdr)
        .child(rows_body)
        .child(card_ftr)
}

// --- Main Render Entry Points ---

fn render(aw: AwaySummary&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let now = kui_ui::now_secs();
    if aw.boot_at < 0.0 || now < aw.boot_at {
        aw.boot_at = now;
    }
    let elapsed = max(0.0, (now - aw.boot_at) as f32);
    let base = root_eid(aw.id_buf);
    let a11y_label = kui::tr(ui, "While you were away summary", "离开期间进展汇总");

    // Responsive container width tracking (`narrow` when `< 460px`, matching away_summary.rs L687-688).
    let measured = ui.bounds_of(measure_eid(base)).size.width;
    if measured > 20.0 {
        aw.measured_width = measured;
    } else if ui.viewport_w > 20.0 {
        aw.measured_width = min(600.0, max(0.0, ui.viewport_w - 32.0));
    }
    let narrow = aw.measured_width < 460.0;

    if aw.loading {
        return build_loading_view(ui, base, a11y_label, aw.measured_width, elapsed, rm, p);
    }

    if aw.empty || aw.items.len == 0 {
        return build_empty_view(ui, base, a11y_label, p);
    }

    // 1. Pre-render interaction handling (Editor typing/Return, Escape fold, button clicks).
    update_interactions(aw, ui, base, zh, rm);

    // 2. Counts & continuous / transient animation frame scheduling.
    let needs_n, failed_n, done_n = count_items(aw.items);
    let total_n = aw.items.len;
    if !rm && needs_n > 0 && !aw.collapsed {
        ui.request_animation_frame();
    }
    if !rm && !aw.collapsed && any_done_clock_active(aw.items, now) {
        ui.request_animation_frame();
    }
    if !rm && aw.thread_chrome && any_reply_animating(aw.replies, now) {
        ui.request_animation_frame();
    }

    let halo_alpha: f32 = if !rm && needs_n > 0 {
        let cyc = frac_f32(elapsed / 2.4);
        if cyc < 0.7 {
            let u = 1.0 - cyc / 0.7;
            u * u
        } else {
            0.0
        }
    } else {
        0.0
    };

    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };
    let row_hover = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.035)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.025)
    };
    let user_bubble_bg = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.07)
    } else {
        kui_ui::rgb(0xf1f1f2)
    };

    // Elapsed absence label honoring initial `aw.time_style`.
    var when_buf: u8[..64] = [];
    match aw.time_style {
        Duration => { when_buf.append(aw.away_duration); },
        Clock => {
            if zh {
                when_buf.append(str("自 ", aw.away_since_clock, " 起"));
            } else {
                when_buf.append(str("since ", aw.away_since_clock));
            }
        },
    }

    // 3. Dual `pro_fold` between folded divider and expanded card (0.24s spring),
    // building each branch lazily only when visible or animating.
    let div_amt = kui::pro_phase(ui, div_fold_phase_eid(base), aw.collapsed, 0.24, 0.24);
    let card_amt = kui::pro_phase(ui, card_fold_phase_eid(base), !aw.collapsed, 0.24, 0.24);

    var summary_region = kui_ui::div(ui).w_full().flex_col();
    if aw.collapsed || div_amt > 0.002 {
        let divider_el = build_divider_el(
            ui,
            base,
            when_buf,
            total_n,
            needs_n,
            failed_n,
            aw.measured_width,
            zh,
            rm,
            p,
        );
        summary_region = summary_region.child(kui::pro_fold(
            ui,
            div_fold_eid(base),
            div_amt,
            32.0,
            divider_el,
        ));
    }
    if !aw.collapsed || card_amt > 0.002 {
        let expanded_card = build_expanded_card(
            ui,
            base,
            aw,
            when_buf,
            needs_n,
            failed_n,
            done_n,
            halo_alpha,
            narrow,
            now,
            rm,
            zh,
            card_bg,
            row_hover,
            p,
        );
        summary_region = summary_region.child(kui::pro_fold(
            ui,
            card_fold_eid(base),
            card_amt,
            326.0,
            kui_ui::div(ui).w_full().flex_col().child(expanded_card),
        ));
    }

    // 6. Optional surrounding thread messages & real interactive composer.
    var thread_col = kui_ui::div(ui)
        .w_full()
        .max_w(600.0)
        .flex_col()
        .gap(14.0);

    if aw.thread_chrome {
        let bubble_max_w = max(120.0, aw.measured_width * 0.88);
        thread_col = thread_col
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .justify_end()
                    .child(
                        kui_ui::div(ui)
                            .min_w_0()
                            .max_w(bubble_max_w)
                            .px_pad(14.0)
                            .py_pad(8.0)
                            .rounded(16.0)
                            .bg(user_bubble_bg)
                            .child(
                                kui_ui::text_el(
                                    ui,
                                    kui::tr(
                                        ui,
                                        "Get ingest onto staging today – ping me if you need anything.",
                                        "今天把数据采集流水线推上预发环境——有需要确认的随时喊我。",
                                    ),
                                )
                                    .text_size(13.0)
                                    .line_height(20.0)
                                    .text_color(p.ink),
                            ),
                    ),
            )
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_center()
                    .gap(10.0)
                    .child(kui::agent_avatar(ui, "claude", 20.0, p.purple, false))
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .child(
                                kui_ui::text_el(
                                    ui,
                                    kui::tr(
                                        ui,
                                        "On it. I’ll split it into tasks and keep going while you’re out.",
                                        "收到，我会拆分为子任务并在你离开期间持续推进。",
                                    ),
                                )
                                    .text_size(13.0)
                                    .text_color(p.ink),
                            ),
                    ),
            );
    }

    thread_col = thread_col.child(summary_region);

    if aw.thread_chrome {
        if aw.replies.len > 0 {
            thread_col = thread_col.child(build_reply_bubbles(
                ui,
                base,
                aw.replies,
                aw.measured_width,
                user_bubble_bg,
                now,
                rm,
                p,
            ));
        }
        thread_col = thread_col.child(build_composer(ui, base, aw, rm, p));
    }

    let root_fv = ui.is_focus_visible(base);
    var root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Region)
        .aria_label(a11y_label)
        .tab_index(0)
        .relative()
        .w_full()
        .py_pad(22.0)
        .px_pad(16.0)
        .flex_col()
        .items_center()
        .border_1()
        .border_color(if root_fv { p.focus } else { kgpui::transparent_black() })
        .when(root_fv) { it.rounded(14.0) }
        .child(
            kui_ui::div(ui)
                .id_u64(measure_eid(base))
                .w_full()
                .max_w(600.0)
                .child(thread_col),
        );

    // 7. Auto-dismissing floating toast (`pro_timed_toast`, hover-pauses, 2.60s expiry).
    if aw.has_toast && aw.toast_msg.len > 0 && aw.toast_timer.started >= 0.0 {
        let t_eid = toast_eid(base);
        let toast_el = kui::pro_timed_toast(ui, t_eid, aw.toast_timer, aw.toast_msg);
        let eff_age = ((if ui.is_hovered(t_eid) && aw.toast_timer.hover_start >= 0.0 {
            aw.toast_timer.hover_start
        } else {
            now
        }) - aw.toast_timer.started - aw.toast_timer.paused) as f32;
        if eff_age >= 2.60 && !kui::pro_toast_inspecting(ui, t_eid, aw.toast_timer) {
            aw.has_toast = false;
        }
        root = root.child(toast_el);
    }

    root
}

// Legacy argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, aw: AwaySummary&) -> kui_ui::El {
    render(aw, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: AwaySummary[16] = [AwaySummary {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("away-summary"); }
    buf48(str("away-summary-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let aw .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        aw = new(sid);
    }
    aw.render(ui)
}
