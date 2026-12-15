// AutonomyDial — Three-stop agent autonomy selector (`Always ask`, `If risky`,
// `Full auto`) with direct-touch drag-scrubbing, liquid `pro_pill_indicator`,
// gliding `pro_fold` + `Slide` action groups, custom PathBuilder icons,
// per-action padlock overrides, and non-negotiable red-line policy toast.
// 1:1 source-level, visual, layout, motion, responsive, and interaction pure-K port of upstream KUI:
//   - registry/src/components/autonomy_dial.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs (L1019-1029)

namespace kui_autonomy_dial;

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
import primitives.direct_touch;
import primitives.family;
import primitives.pro_icons;
import primitives.brand_mark;
import components.pro_chrome;

// --- Constants & Capacity Limits ---

const MAX_ACTIONS: i64 = 24;
const MAX_EVENTS: i64 = 16;
const PI_F: f32 = 3.14159265;
const CARD_MAX_W: f32 = 408.0;
const NARROW_BREAKPOINT: f32 = 340.0;
const TOAST_LIFETIME_SECS: f32 = 2.60;

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:autonomy_dial:slot0",  "demo:autonomy_dial:slot1",
    "demo:autonomy_dial:slot2",  "demo:autonomy_dial:slot3",
    "demo:autonomy_dial:slot4",  "demo:autonomy_dial:slot5",
    "demo:autonomy_dial:slot6",  "demo:autonomy_dial:slot7",
    "demo:autonomy_dial:slot8",  "demo:autonomy_dial:slot9",
    "demo:autonomy_dial:slot10", "demo:autonomy_dial:slot11",
    "demo:autonomy_dial:slot12", "demo:autonomy_dial:slot13",
    "demo:autonomy_dial:slot14", "demo:autonomy_dial:slot15",
];

// --- ElementId Helpers (1:1 with `pro_eid(&self.id, ...)` in autonomy_dial.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn card_eid(base: u64) -> u64 { eid_key(base, "dial-card") }
fn seg_bar_eid(base: u64) -> u64 { eid_key(base, "dial-scrub-bar") }
fn cnt_auto_eid(base: u64) -> u64 { eid_key(base, "cnt-auto") }
fn cnt_ask_eid(base: u64) -> u64 { eid_key(base, "cnt-ask") }
fn auto_empty_eid(base: u64) -> u64 { eid_key(base, "auto-empty") }
fn auto_empty_phase_eid(base: u64) -> u64 { eid_key(base, "auto-empty-p") }
fn ask_empty_eid(base: u64) -> u64 { eid_key(base, "ask-empty") }
fn ask_empty_phase_eid(base: u64) -> u64 { eid_key(base, "ask-empty-p") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "dial-toast") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "dial-loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "dial-empty") }

fn seg_level_eid(base: u64, lv: AutonomyLevel) -> u64 {
    eid_key(base, str("lvl-", level_key(lv)))
}

fn row_item_eid(base: u64, in_ask: bool, action_id: const u8[:]) -> u64 {
    eid_key(base, str("row-", if in_ask { "ask-" } else { "auto-" }, action_id))
}

fn row_hov_eid(base: u64, in_ask: bool, action_id: const u8[:]) -> u64 {
    eid_key(base, str("rhov-", if in_ask { "ask-" } else { "auto-" }, action_id))
}

fn pin_btn_eid(base: u64, in_ask: bool, action_id: const u8[:]) -> u64 {
    eid_key(base, str("pin-", if in_ask { "ask-" } else { "auto-" }, action_id))
}

fn pin_prs_eid(base: u64, in_ask: bool, action_id: const u8[:]) -> u64 {
    eid_key(base, str("pprs-", if in_ask { "ask-" } else { "auto-" }, action_id))
}

fn auto_fold_eid(base: u64, action_id: const u8[:]) -> u64 {
    eid_key(base, str("auto-f-", action_id))
}

fn auto_fold_phase_eid(base: u64, action_id: const u8[:]) -> u64 {
    eid_key(base, str("auto-fp-", action_id))
}

fn ask_fold_eid(base: u64, action_id: const u8[:]) -> u64 {
    eid_key(base, str("ask-f-", action_id))
}

fn ask_fold_phase_eid(base: u64, action_id: const u8[:]) -> u64 {
    eid_key(base, str("ask-fp-", action_id))
}

// --- UTF-8 Safe Bounded Buffer & String Helpers ---

fn utf8_clip(src: const u8[:], cap: i64) -> i64 {
    var n = min(src.len, cap);
    while n > 0 && n < src.len && (src[n] & 0xc0) == 0x80 {
        n -= 1;
    }
    n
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

fn buf80(src: const u8[:]) -> u8[..80] {
    var out: u8[..80] = [];
    let n = utf8_clip(src, 80);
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

fn bytes_cmp(lhs: const u8[:], rhs: const u8[:]) -> i64 {
    let n = min(lhs.len, rhs.len);
    var idx: i64 = 0;
    while idx < n {
        if lhs[idx] < rhs[idx] { return -1; }
        if lhs[idx] > rhs[idx] { return 1; }
        idx += 1;
    }
    if lhs.len < rhs.len { return -1; }
    if lhs.len > rhs.len { return 1; }
    0
}

fn frac_f32(val: f32) -> f32 {
    let fl = floor(val as f64) as f32;
    val - fl
}

fn is_chinese(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

// --- Public Data Types & Builders (1:1 Rust Parity with autonomy_dial.rs) ---

// Three-stop autonomy tier for `AutonomyDial`.
enum AutonomyLevel {
    AlwaysAsk,
    IfRisky,
    FullAuto,
}

fn level_key(lv: AutonomyLevel) -> const u8[:] {
    match lv {
        AlwaysAsk => "always-ask",
        IfRisky => "if-risky",
        FullAuto => "full-auto",
    }
}

fn level_index(lv: AutonomyLevel) -> i64 {
    match lv {
        AlwaysAsk => 0,
        IfRisky => 1,
        FullAuto => 2,
    }
}

fn level_from_index(idx: i64) -> AutonomyLevel {
    if idx <= 0 { return AutonomyLevel.AlwaysAsk; }
    if idx == 1 { return AutonomyLevel.IfRisky; }
    AutonomyLevel.FullAuto
}

fn level_label(ui: const kui_ui::Ui&, lv: AutonomyLevel) -> const u8[:] {
    match lv {
        AlwaysAsk => kui::tr(ui, "Always ask", "每次询问"),
        IfRisky => kui::tr(ui, "If risky", "有风险时询问"),
        FullAuto => kui::tr(ui, "Full auto", "全自动"),
    }
}

// Risk classification of an `AutonomyAction`.
enum AutonomyActionRisk {
    Safe,
    Risky,
    Destructive,
}

// Workspace action governed by `AutonomyDial`.
struct AutonomyAction {
    id: u8[..32] = [],
    label: u8[..80] = [],
    has_label_zh: bool = false,
    label_zh: u8[..80] = [],
    has_detail: bool = false,
    detail: u8[..80] = [],
    has_detail_zh: bool = false,
    detail_zh: u8[..80] = [],
    risk: AutonomyActionRisk = AutonomyActionRisk.Safe,
    has_app: bool = false,
    app: u8[..32] = [],
    icon: kui::ProIcon = kui::ProIcon.Bolt,
    red_line: bool = false,
}

fn action_new(
    aid: const u8[:],
    label: const u8[:],
    risk: AutonomyActionRisk,
) -> AutonomyAction {
    AutonomyAction {
        id: buf32(aid),
        label: buf80(label),
        has_label_zh: false,
        label_zh: [],
        has_detail: false,
        detail: [],
        has_detail_zh: false,
        detail_zh: [],
        risk: risk,
        has_app: false,
        app: [],
        icon: kui::ProIcon.Bolt,
        red_line: false,
    }
}

fn new(
    aid: const u8[:],
    label: const u8[:],
    risk: AutonomyActionRisk,
) -> AutonomyAction {
    action_new(aid, label, risk)
}

fn with_label_zh(act: AutonomyAction, zh: const u8[:]) -> AutonomyAction {
    var out = act;
    out.has_label_zh = zh.len > 0;
    out.label_zh = buf80(zh);
    out
}

fn with_detail(act: AutonomyAction, detail: const u8[:]) -> AutonomyAction {
    var out = act;
    out.has_detail = detail.len > 0;
    out.detail = buf80(detail);
    out
}

fn with_detail_zh(act: AutonomyAction, zh: const u8[:]) -> AutonomyAction {
    var out = act;
    out.has_detail_zh = zh.len > 0;
    out.detail_zh = buf80(zh);
    out
}

fn with_app(act: AutonomyAction, app: const u8[:]) -> AutonomyAction {
    var out = act;
    out.has_app = app.len > 0;
    out.app = buf32(app);
    out
}

fn with_icon(act: AutonomyAction, icon: kui::ProIcon) -> AutonomyAction {
    var out = act;
    out.icon = icon;
    out
}

fn with_red_line(act: AutonomyAction, red_line: bool) -> AutonomyAction {
    var out = act;
    out.red_line = red_line;
    out
}

// --- ID Set, Row Move Slide, & Event Types ---

struct DialIdKey {
    id: u8[..32] = [],
}

struct DialRowMove {
    action_id: u8[..32] = [],
    slide: kui_ui::Slide = kui_ui::Slide {},
}

// Events emitted by `AutonomyDial` (1:1 with Rust `AutonomyDialEvent`).
enum AutonomyDialEvent {
    LevelChanged {
        level: AutonomyLevel,
    },
    PinnedChanged {
        action_id: u8[..32],
        locked: bool,
        pinned: DialIdKey[..24],
    },
}

fn id_set_contains(items: const DialIdKey[:], target: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < items.len {
        if bytes_eq(items[idx].id, target) { return true; }
        idx += 1;
    }
    false
}

fn id_set_insert(items: DialIdKey[..24]&, target: const u8[:]) {
    if id_set_contains(items, target) { return; }
    if items.len < MAX_ACTIONS {
        items.push(DialIdKey { id: buf32(target) });
    }
}

fn id_set_remove(items: DialIdKey[..24]&, target: const u8[:]) {
    var pos: i64 = -1;
    var idx: i64 = 0;
    while idx < items.len {
        if bytes_eq(items[idx].id, target) {
            pos = idx;
            break;
        }
        idx += 1;
    }
    if pos < 0 { return; }
    var shift = pos;
    while shift + 1 < items.len {
        items[shift] = items[shift + 1];
        shift += 1;
    }
    items.resize(items.len - 1);
}

fn sorted_id_copy(items: const DialIdKey[:]) -> DialIdKey[..24] {
    var out: DialIdKey[..24] = [];
    var idx: i64 = 0;
    while idx < items.len && out.len < MAX_ACTIONS {
        out.push(items[idx]);
        idx += 1;
    }
    // Insertion sort lexicographically by UTF-8 bytes (matches Rust `sorted.sort_by(...)`).
    var i: i64 = 1;
    while i < out.len {
        let key_item = out[i];
        var j = i - 1;
        while j >= 0 && bytes_cmp(out[j].id, key_item.id) > 0 {
            out[j + 1] = out[j];
            j -= 1;
        }
        out[j + 1] = key_item;
        i += 1;
    }
    out
}

fn slice_contains_id(ids: const (const u8[:])[:], target: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < ids.len {
        if bytes_eq(ids[idx], target) { return true; }
        idx += 1;
    }
    false
}

// --- Pure Runtime Rule: `asks_first` (1:1 with autonomy_dial.rs L377-390) ---

fn asks_first(action: const AutonomyAction&, level: AutonomyLevel, is_pinned_flag: bool) -> bool {
    if action.red_line || is_pinned_flag {
        return true;
    }
    match level {
        AlwaysAsk => true,
        IfRisky => action.risk != AutonomyActionRisk.Safe,
        FullAuto => false,
    }
}

fn asks_first(action: const AutonomyAction&, level: AutonomyLevel, pinned: const DialIdKey[:]) -> bool {
    asks_first(action, level, id_set_contains(pinned, action.id))
}

fn asks_first(action: const AutonomyAction&, level: AutonomyLevel, pinned_ids: const (const u8[:])[:]) -> bool {
    asks_first(action, level, slice_contains_id(pinned_ids, action.id))
}

// --- Default Actions (1:1 with autonomy_dial.rs L410-424) ---

fn default_actions() -> AutonomyAction[..24] {
    var out: AutonomyAction[..24] = [];
    out.push(
        action_new("read", "Read files and docs", AutonomyActionRisk.Safe)
            .with_label_zh("读取文档与知识库")
            .with_app("notion"),
    );
    out.push(
        action_new("draft", "Draft emails", AutonomyActionRisk.Safe)
            .with_label_zh("起草邮件草稿")
            .with_app("gmail"),
    );
    out.push(
        action_new("crm", "Update CRM records", AutonomyActionRisk.Risky)
            .with_label_zh("更新 CRM 客户记录")
            .with_app("hubspot"),
    );
    out.push(
        action_new("send", "Send emails", AutonomyActionRisk.Risky)
            .with_label_zh("对外发送邮件")
            .with_app("gmail"),
    );
    out.push(
        action_new("delete", "Delete files", AutonomyActionRisk.Destructive)
            .with_label_zh("删除云端文件")
            .with_app("google drive"),
    );
    out.push(
        action_new("spend", "Spend money", AutonomyActionRisk.Destructive)
            .with_label_zh("执行资金扣款")
            .with_app("stripe")
            .with_red_line(false),
    );
    out
}

// --- Primary Component State (`AutonomyDial`) ---

struct AutonomyDial {
    id_buf: u8[..48] = [],
    title: u8[..80] = [],
    has_title_zh: bool = false,
    title_zh: u8[..80] = [],
    subtitle: u8[..128] = [],
    has_subtitle_zh: bool = false,
    subtitle_zh: u8[..128] = [],
    level: AutonomyLevel = AutonomyLevel.FullAuto,
    actions: AutonomyAction[..24] = [],
    pinned: DialIdKey[..24] = [],
    has_hovered_row: bool = false,
    hovered_row: u8[..32] = [],
    row_moves: DialRowMove[..24] = [],
    scrub_active: bool = false,
    scrub_start_x: f32 = 0.0,
    scrub_initial_level: AutonomyLevel = AutonomyLevel.FullAuto,
    suppress_seg_click: bool = false,
    velocity: kui::VelocityTracker = kui::VelocityTracker {},
    last_release_velocity: f32 = 0.0,
    measured_width: f32 = 400.0,
    has_toast: bool = false,
    toast_is_redline: bool = false,
    toast_msg: u8[..128] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    loading: bool = false,
    empty: bool = false,
    started_at: f64 = -1.0,
    event_log: AutonomyDialEvent[..16] = [],
}

fn new(dial_id: const u8[:] = "autonomy-dial") -> AutonomyDial {
    var pinned_init: DialIdKey[..24] = [];
    pinned_init.push(DialIdKey { id: buf32("spend") });
    AutonomyDial {
        id_buf: buf48(dial_id),
        title: buf80("Sales agent"),
        has_title_zh: false,
        title_zh: [],
        subtitle: buf128("What it may do without asking you"),
        has_subtitle_zh: false,
        subtitle_zh: [],
        level: AutonomyLevel.FullAuto,
        actions: default_actions(),
        pinned: pinned_init,
        has_hovered_row: false,
        hovered_row: [],
        row_moves: [],
        scrub_active: false,
        scrub_start_x: 0.0,
        scrub_initial_level: AutonomyLevel.FullAuto,
        suppress_seg_click: false,
        velocity: kui::VelocityTracker {},
        last_release_velocity: 0.0,
        measured_width: 400.0,
        has_toast: false,
        toast_is_redline: false,
        toast_msg: [],
        toast_timer: kui::ProToastTimer {},
        loading: false,
        empty: false,
        started_at: kui_ui::now_secs(),
        event_log: [],
    }
}

fn populate_default_dial(ad: AutonomyDial&) {
    ad = new("autonomy-dial");
}

// --- Builders (1:1 with autonomy_dial.rs L496-540) ---

fn with_title(ad: AutonomyDial, title: const u8[:]) -> AutonomyDial {
    var out = ad;
    out.title = buf80(title);
    out
}

fn with_title_zh(ad: AutonomyDial, zh: const u8[:]) -> AutonomyDial {
    var out = ad;
    out.has_title_zh = zh.len > 0;
    out.title_zh = buf80(zh);
    out
}

fn with_subtitle(ad: AutonomyDial, subtitle: const u8[:]) -> AutonomyDial {
    var out = ad;
    out.subtitle = buf128(subtitle);
    out
}

fn with_subtitle_zh(ad: AutonomyDial, zh: const u8[:]) -> AutonomyDial {
    var out = ad;
    out.has_subtitle_zh = zh.len > 0;
    out.subtitle_zh = buf128(zh);
    out
}

fn with_level(ad: AutonomyDial, lv: AutonomyLevel) -> AutonomyDial {
    var out = ad;
    out.level = lv;
    out
}

fn with_actions(ad: AutonomyDial, items: const AutonomyAction[:]) -> AutonomyDial {
    var out = ad;
    out.actions.resize(0);
    var idx: i64 = 0;
    while idx < items.len && out.actions.len < MAX_ACTIONS {
        out.actions.push(items[idx]);
        idx += 1;
    }
    out
}

fn with_pinned(ad: AutonomyDial, ids: const (const u8[:])[:]) -> AutonomyDial {
    var out = ad;
    out.pinned.resize(0);
    var idx: i64 = 0;
    while idx < ids.len {
        id_set_insert(out.pinned, ids[idx]);
        idx += 1;
    }
    out
}

fn with_loading(ad: AutonomyDial, loading: bool) -> AutonomyDial {
    var out = ad;
    out.loading = loading;
    out
}

fn with_empty(ad: AutonomyDial, empty: bool) -> AutonomyDial {
    var out = ad;
    out.empty = empty;
    out
}

// --- Queries, Events, & State Mutators (1:1 with autonomy_dial.rs L542-682) ---

fn id(ad: const AutonomyDial&) -> const u8[:] {
    ad.id_buf
}

fn level(ad: const AutonomyDial&) -> AutonomyLevel {
    ad.level
}

fn actions(ad: const AutonomyDial&) -> const AutonomyAction[:] {
    ad.actions
}

fn is_pinned(ad: const AutonomyDial&, action_id: const u8[:]) -> bool {
    id_set_contains(ad.pinned, action_id)
}

fn pinned_ids(ad: const AutonomyDial&) -> const DialIdKey[:] {
    ad.pinned
}

fn set_loading(ad: AutonomyDial&, loading: bool) {
    ad.loading = loading;
}

fn is_loading(ad: const AutonomyDial&) -> bool {
    ad.loading
}

fn set_empty(ad: AutonomyDial&, empty: bool) {
    ad.empty = empty;
}

fn is_empty(ad: const AutonomyDial&) -> bool {
    ad.empty
}

fn has_active_toast(ad: const AutonomyDial&) -> bool {
    if !ad.has_toast { return false; }
    let now = kui_ui::now_secs();
    let eff_now = if ad.toast_timer.hover_start >= 0.0 { ad.toast_timer.hover_start } else { now };
    let age = max(0.0, (eff_now - ad.toast_timer.started - ad.toast_timer.paused) as f32);
    age < TOAST_LIFETIME_SECS
}

fn count_partition_slice(
    items: const AutonomyAction[:],
    lv: AutonomyLevel,
    pinned: const DialIdKey[:],
) -> i64, i64 {
    var auto_n: i64 = 0;
    var ask_n: i64 = 0;
    var idx: i64 = 0;
    while idx < items.len {
        if asks_first(items[idx], lv, pinned) {
            ask_n += 1;
        } else {
            auto_n += 1;
        }
        idx += 1;
    }
    return auto_n, ask_n;
}

fn partition_counts(ad: const AutonomyDial&) -> i64, i64 {
    count_partition_slice(ad.actions, ad.level, ad.pinned)
}

fn emit_event(ad: AutonomyDial&, ev: AutonomyDialEvent) {
    if ad.event_log.len < MAX_EVENTS {
        ad.event_log.push(ev);
    } else {
        var idx: i64 = 1;
        while idx < ad.event_log.len {
            ad.event_log[idx - 1] = ad.event_log[idx];
            idx += 1;
        }
        ad.event_log[ad.event_log.len - 1] = ev;
    }
}

fn events(ad: const AutonomyDial&) -> const AutonomyDialEvent[:] {
    ad.event_log
}

fn clear_events(ad: AutonomyDial&) {
    ad.event_log.resize(0);
}

fn drain_events(ad: AutonomyDial&) -> AutonomyDialEvent[..16] {
    let out = ad.event_log;
    ad.event_log.resize(0);
    out
}

fn find_row_move_idx(moves: const DialRowMove[:], action_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < moves.len {
        if bytes_eq(moves[idx].action_id, action_id) { return idx; }
        idx += 1;
    }
    -1
}

fn trigger_row_move(moves: DialRowMove[..24]&, action_id: const u8[:], start_dy: f32, rm: bool) {
    let existing = find_row_move_idx(moves, action_id);
    if existing >= 0 {
        moves[existing].slide.reset(start_dy);
        moves[existing].slide.duration(0.0, 0.28, rm);
        return;
    }
    if moves.len < MAX_ACTIONS {
        var sl = kui_ui::slide_new(start_dy);
        sl.duration(0.0, 0.28, rm);
        moves.push(DialRowMove {
            action_id: buf32(action_id),
            slide: sl,
        });
    }
}

fn trigger_level_crossings(
    items: const AutonomyAction[:],
    prev: AutonomyLevel,
    next: AutonomyLevel,
    pinned: const DialIdKey[:],
    moves: DialRowMove[..24]&,
    rm: bool,
) {
    var idx: i64 = 0;
    while idx < items.len {
        let was_ask = asks_first(items[idx], prev, pinned);
        let now_ask = asks_first(items[idx], next, pinned);
        if was_ask != now_ask {
            let start_dy: f32 = if now_ask { -14.0 } else { 14.0 };
            trigger_row_move(moves, items[idx].id, start_dy, rm);
        }
        idx += 1;
    }
}

fn set_level_with_motion(ad: AutonomyDial&, next: AutonomyLevel, rm: bool) {
    if ad.level == next { return; }
    let prev = ad.level;
    ad.level = next;
    trigger_level_crossings(ad.actions, prev, next, ad.pinned, ad.row_moves, rm);
    ad.emit_event(AutonomyDialEvent.LevelChanged { level: next });
}

fn set_level(ad: AutonomyDial&, next: AutonomyLevel) {
    set_level_with_motion(ad, next, kui::disabled_motion());
}

fn find_action_idx(items: const AutonomyAction[:], action_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < items.len {
        if bytes_eq(items[idx].id, action_id) { return idx; }
        idx += 1;
    }
    -1
}

fn toggle_pin_with_context(ad: AutonomyDial&, action_id: const u8[:], zh: bool, rm: bool) {
    let pos = find_action_idx(ad.actions, action_id);
    if pos < 0 { return; }
    let is_red = ad.actions[pos].red_line;
    if is_red {
        let msg: const u8[:] = if zh {
            "红线安全策略：此操作必须始终询问确认"
        } else {
            "Red-line policy: this action always asks first"
        };
        ad.has_toast = true;
        ad.toast_is_redline = true;
        ad.toast_msg = buf128(msg);
        ad.toast_timer = kui::ProToastTimer {
            started: kui_ui::now_secs(),
            paused: 0.0,
            hover_start: -1.0,
        };
        return;
    }

    let was_ask = asks_first(ad.actions[pos], ad.level, ad.pinned);
    let act_id = ad.actions[pos].id;
    var locked = false;
    if id_set_contains(ad.pinned, act_id) {
        id_set_remove(ad.pinned, act_id);
        locked = false;
    } else {
        id_set_insert(ad.pinned, act_id);
        locked = true;
    }

    let now_ask = asks_first(ad.actions[pos], ad.level, ad.pinned);
    if was_ask != now_ask {
        let start_dy: f32 = if now_ask { -14.0 } else { 14.0 };
        trigger_row_move(ad.row_moves, act_id, start_dy, rm);
    }

    ad.emit_event(AutonomyDialEvent.PinnedChanged {
        action_id: act_id,
        locked: locked,
        pinned: sorted_id_copy(ad.pinned),
    });
}

fn toggle_pin(ad: AutonomyDial&, action_id: const u8[:]) {
    let zh = kui::ui_language() == kui::UiLanguage.Chinese;
    toggle_pin_with_context(ad, action_id, zh, kui::disabled_motion());
}

// --- Direct-Touch Scrubbing Helpers (`primitives/direct_touch.k`, 1:1 with autonomy_dial.rs L590-634) ---

fn level_at_x(seg_bounds: kui_ui::Bounds, x_px: f32) -> AutonomyLevel, bool {
    let inner_w = seg_bounds.size.width - 5.0;
    if inner_w <= 4.0 {
        return AutonomyLevel.IfRisky, false;
    }
    let inner_left = seg_bounds.origin.x + 2.5;
    let frac = kui_ui::clampf((x_px - inner_left) / inner_w, 0.0, 0.9999);
    let idx = floor((frac * 3.0) as f64) as i64;
    return level_from_index(min(2, max(0, idx))), true;
}

fn begin_scrub(ad: AutonomyDial&, seg_bounds: kui_ui::Bounds, x_px: f32, rm: bool) {
    ad.suppress_seg_click = false;
    ad.scrub_active = true;
    ad.scrub_start_x = x_px;
    ad.scrub_initial_level = ad.level;
    kui::begin_drag(ad.velocity, x_px);
    let lv, ok = level_at_x(seg_bounds, x_px);
    if ok {
        set_level_with_motion(ad, lv, rm);
    }
}

fn move_scrub(ad: AutonomyDial&, seg_bounds: kui_ui::Bounds, x_px: f32, rm: bool) {
    if !ad.scrub_active { return; }
    kui::update_drag(ad.velocity, x_px);
    if abs(x_px - ad.scrub_start_x) > 3.5 {
        ad.suppress_seg_click = true;
    }
    let lv, ok = level_at_x(seg_bounds, x_px);
    if ok {
        set_level_with_motion(ad, lv, rm);
    }
}

fn end_scrub(ad: AutonomyDial&, cancelled: bool, rm: bool) {
    if !ad.scrub_active { return; }
    let initial = ad.scrub_initial_level;
    ad.scrub_active = false;
    ad.last_release_velocity = kui::end_drag(ad.velocity);
    if cancelled {
        set_level_with_motion(ad, initial, rm);
    }
}

// --- Custom Vector Icons (Exact 1:1 Geometry with autonomy_dial.rs L30-254) ---

fn sparkle_header_icon(ui: kui_ui::Ui&, side: f32, color: kgpui::Hsla) -> kui_ui::El {
    if side <= 2.0 {
        return kui_ui::div(ui).size(side).flex_none();
    }
    var dl = kui_ui::DrawList { .. };
    let cx_u: f32 = 0.48;
    let cy_v: f32 = 0.44;
    let r_outer: f32 = 0.37;
    let r_inner: f32 = 0.105;
    let d = r_inner * 0.72;

    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kui_ui::point(cx_u * side, (cy_v - r_outer) * side));
    pb.quad_to(
        kui_ui::point((cx_u + d) * side, (cy_v - d) * side),
        kui_ui::point((cx_u + r_outer) * side, cy_v * side),
    );
    pb.quad_to(
        kui_ui::point((cx_u + d) * side, (cy_v + d) * side),
        kui_ui::point(cx_u * side, (cy_v + r_outer) * side),
    );
    pb.quad_to(
        kui_ui::point((cx_u - d) * side, (cy_v + d) * side),
        kui_ui::point((cx_u - r_outer) * side, cy_v * side),
    );
    pb.quad_to(
        kui_ui::point((cx_u - d) * side, (cy_v - d) * side),
        kui_ui::point(cx_u * side, (cy_v - r_outer) * side),
    );
    pb.close();
    pb.fill_into(dl, color);

    let dot_r = max(1.1, side * 0.085);
    var dot = kui_ui::PathBuilder { .. };
    dot.add_circle(0.82 * side, 0.80 * side, dot_r, 12);
    dot.fill_into(dl, color.opacity(0.62));
    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

fn warn_triangle_icon(ui: kui_ui::Ui&, side: f32, color: kgpui::Hsla) -> kui_ui::El {
    let s = side / 24.0;
    if s <= 0.05 {
        return kui_ui::div(ui).size(side).flex_none();
    }
    var dl = kui_ui::DrawList { .. };
    let sw = kui_ui::clampf(1.75 * s, 1.05, 1.8);

    // Rounded triangle matching Rust PathBuilder::curve_to coordinates (`autonomy_dial.rs` L100-107)
    var tri = kui_ui::PathBuilder { .. };
    tri.move_to(kui_ui::point(10.6 * s, 4.4 * s));
    tri.quad_to(kui_ui::point(12.0 * s, 2.3 * s), kui_ui::point(13.4 * s, 4.4 * s));
    tri.line_to(kui_ui::point(20.6 * s, 17.2 * s));
    tri.quad_to(kui_ui::point(21.6 * s, 19.8 * s), kui_ui::point(19.1 * s, 20.2 * s));
    tri.line_to(kui_ui::point(4.9 * s, 20.2 * s));
    tri.quad_to(kui_ui::point(2.4 * s, 19.8 * s), kui_ui::point(3.4 * s, 17.2 * s));
    tri.close();
    tri.stroke_into(dl, sw, color, true);

    var stem = kui_ui::PathBuilder { .. };
    stem.move_to(kui_ui::point(12.0 * s, 9.2 * s));
    stem.line_to(kui_ui::point(12.0 * s, 13.5 * s));
    stem.stroke_into(dl, sw, color, true);

    let r = max(0.85, 1.15 * s);
    var dot = kui_ui::PathBuilder { .. };
    dot.add_circle(12.0 * s, 16.7 * s, r, 12);
    dot.fill_into(dl, color);
    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

fn danger_diamond_icon(ui: kui_ui::Ui&, side: f32, color: kgpui::Hsla) -> kui_ui::El {
    let s = side / 24.0;
    if s <= 0.05 {
        return kui_ui::div(ui).size(side).flex_none();
    }
    var dl = kui_ui::DrawList { .. };
    let sw = kui_ui::clampf(1.75 * s, 1.05, 1.8);

    // Rounded diamond matching Rust PathBuilder::curve_to coordinates (`autonomy_dial.rs` L151-160)
    var dia = kui_ui::PathBuilder { .. };
    dia.move_to(kui_ui::point(10.3 * s, 3.5 * s));
    dia.quad_to(kui_ui::point(12.0 * s, 1.8 * s), kui_ui::point(13.7 * s, 3.5 * s));
    dia.line_to(kui_ui::point(20.5 * s, 10.3 * s));
    dia.quad_to(kui_ui::point(22.2 * s, 12.0 * s), kui_ui::point(20.5 * s, 13.7 * s));
    dia.line_to(kui_ui::point(13.7 * s, 20.5 * s));
    dia.quad_to(kui_ui::point(12.0 * s, 22.2 * s), kui_ui::point(10.3 * s, 20.5 * s));
    dia.line_to(kui_ui::point(3.5 * s, 13.7 * s));
    dia.quad_to(kui_ui::point(1.8 * s, 12.0 * s), kui_ui::point(3.5 * s, 10.3 * s));
    dia.close();
    dia.stroke_into(dl, sw, color, true);

    var stem = kui_ui::PathBuilder { .. };
    stem.move_to(kui_ui::point(12.0 * s, 8.1 * s));
    stem.line_to(kui_ui::point(12.0 * s, 12.6 * s));
    stem.stroke_into(dl, sw, color, true);

    let r = max(0.85, 1.15 * s);
    var dot = kui_ui::PathBuilder { .. };
    dot.add_circle(12.0 * s, 15.9 * s, r, 12);
    dot.fill_into(dl, color);
    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

fn padlock_icon(ui: kui_ui::Ui&, side: f32, locked: bool, color: kgpui::Hsla) -> kui_ui::El {
    let s = side / 24.0;
    if s <= 0.05 {
        return kui_ui::div(ui).size(side).flex_none();
    }
    var dl = kui_ui::DrawList { .. };
    let sw = kui_ui::clampf(1.65 * s, 1.1, 1.7);

    // Rounded padlock body (`autonomy_dial.rs` L204-211)
    var body = kui_ui::PathBuilder { .. };
    body.add_rounded_rect(4.5 * s, 9.5 * s, 15.0 * s, 11.8 * s, 3.6 * s, 3.6 * s);
    body.stroke_into(dl, sw, color, true);

    // Shackle arc (`autonomy_dial.rs` L213-229)
    var shackle = kui_ui::PathBuilder { .. };
    shackle.move_to(kui_ui::point(7.7 * s, 9.5 * s));
    shackle.line_to(kui_ui::point(7.7 * s, 6.6 * s));
    let end_a: f32 = if locked { 0.0 } else { -0.45 };
    let steps: i64 = 12;
    var step_i: i64 = 0;
    while step_i <= steps {
        let frac = (step_i as f32) / steps;
        let ang = -PI_F + frac * (PI_F + end_a);
        shackle.line_to(kui_ui::point((12.0 + 4.3 * cos(ang)) * s, (6.6 + 4.3 * sin(ang)) * s));
        step_i += 1;
    }
    if locked {
        shackle.line_to(kui_ui::point(16.3 * s, 9.5 * s));
    }
    shackle.stroke_into(dl, sw, color, true);

    // Keyhole (`autonomy_dial.rs` L231-248)
    let kr = max(0.8, 1.05 * s);
    var kh = kui_ui::PathBuilder { .. };
    kh.add_circle(12.0 * s, 14.3 * s, kr, 12);
    kh.fill_into(dl, color);

    var key_stem = kui_ui::PathBuilder { .. };
    key_stem.move_to(kui_ui::point(12.0 * s, 14.6 * s));
    key_stem.line_to(kui_ui::point(12.0 * s, 17.4 * s));
    key_stem.stroke_into(dl, sw, color, true);

    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

// --- Visual, Shadow, Artwork, & Localization Helpers ---

fn dial_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// Resolve bare multicolor app artwork or provider BrandMark (1:1 with Rust `pro_app_artwork`).
fn dial_app_artwork(
    ui: kui_ui::Ui&,
    name: const u8[:],
    side: f32,
    fallback_color: kgpui::Hsla,
) -> kui_ui::El, bool {
    if name.len == 0 {
        return kui_ui::div(ui), false;
    }
    let art = kui::pro_app_artwork(name);
    if art.len > 0 {
        return kui_ui::svg_el(ui, art, side, 24.0, fallback_color), true;
    }
    let bm, ok = kui::infer_app_brand(name);
    if ok {
        return kui::brand_mark_el(ui, bm, side, fallback_color), true;
    }
    return kui_ui::div(ui), false;
}

fn localized_title(ui: const kui_ui::Ui&, ad: const AutonomyDial&) -> const u8[:] {
    let zh = is_chinese(ui);
    if zh && ad.has_title_zh { return ad.title_zh; }
    if bytes_eq(ad.title, "Sales agent") {
        return kui::tr(ui, "Sales agent", "销售智能体");
    }
    ad.title
}

fn localized_subtitle(ui: const kui_ui::Ui&, ad: const AutonomyDial&) -> const u8[:] {
    let zh = is_chinese(ui);
    if zh && ad.has_subtitle_zh { return ad.subtitle_zh; }
    if bytes_eq(ad.subtitle, "What it may do without asking you") {
        return kui::tr(
            ui,
            "What it may do without asking you",
            "无需提前询问即可自主执行的操作范围",
        );
    }
    ad.subtitle
}

fn localized_action_label(ui: const kui_ui::Ui&, act: const AutonomyAction&) -> const u8[:] {
    let zh = is_chinese(ui);
    if zh && act.has_label_zh { return act.label_zh; }
    if bytes_eq(act.label, "Read files and docs") {
        return kui::tr(ui, "Read files and docs", "读取文档与知识库");
    }
    if bytes_eq(act.label, "Draft emails") {
        return kui::tr(ui, "Draft emails", "起草邮件草稿");
    }
    if bytes_eq(act.label, "Update CRM records") {
        return kui::tr(ui, "Update CRM records", "更新 CRM 客户记录");
    }
    if bytes_eq(act.label, "Send emails") {
        return kui::tr(ui, "Send emails", "对外发送邮件");
    }
    if bytes_eq(act.label, "Delete files") {
        return kui::tr(ui, "Delete files", "删除云端文件");
    }
    if bytes_eq(act.label, "Spend money") {
        return kui::tr(ui, "Spend money", "执行资金扣款");
    }
    act.label
}

fn localized_action_detail(ui: const kui_ui::Ui&, act: const AutonomyAction&) -> const u8[:] {
    if is_chinese(ui) && act.has_detail_zh { return act.detail_zh; }
    act.detail
}

// --- Focus & Interaction Helpers (libtcc -O2 safe slice loops) ---

fn is_any_pin_focused(ui: const kui_ui::Ui&, base: u64, items: const AutonomyAction[:]) -> bool {
    var idx: i64 = 0;
    while idx < items.len {
        if ui.is_focused(pin_btn_eid(base, false, items[idx].id))
            || ui.is_focused(pin_btn_eid(base, true, items[idx].id))
        {
            return true;
        }
        idx += 1;
    }
    false
}

fn is_any_seg_focused(ui: const kui_ui::Ui&, base: u64) -> bool {
    ui.is_focused(seg_level_eid(base, AutonomyLevel.AlwaysAsk))
        || ui.is_focused(seg_level_eid(base, AutonomyLevel.IfRisky))
        || ui.is_focused(seg_level_eid(base, AutonomyLevel.FullAuto))
}

fn is_dial_focused(ui: const kui_ui::Ui&, base: u64, items: const AutonomyAction[:]) -> bool {
    ui.is_focused(base)
        || ui.is_focused(seg_bar_eid(base))
        || is_any_seg_focused(ui, base)
        || is_any_pin_focused(ui, base, items)
}

fn process_pin_clicks(
    ad: AutonomyDial&,
    ui: kui_ui::Ui&,
    base: u64,
    zh: bool,
    rm: bool,
) {
    let n = ad.actions.len;
    var idx: i64 = 0;
    while idx < n {
        let act_id = ad.actions[idx].id;
        let pin_auto = pin_btn_eid(base, false, act_id);
        let pin_ask = pin_btn_eid(base, true, act_id);
        let clicked_auto = ui.was_clicked(pin_auto);
        let clicked_ask = ui.was_clicked(pin_ask);
        if clicked_auto || clicked_ask {
            let had_focus = (clicked_auto && ui.is_focused(pin_auto))
                || (clicked_ask && ui.is_focused(pin_ask));
            let was_kb = ui.focus_visible;
            let before_ask = asks_first(ad.actions[idx], ad.level, ad.pinned);
            toggle_pin_with_context(ad, act_id, zh, rm);
            let after_ask = asks_first(ad.actions[idx], ad.level, ad.pinned);
            if had_focus && before_ask != after_ask {
                ui.set_focus(pin_btn_eid(base, after_ask, act_id), was_kb);
            }
            return;
        }
        idx += 1;
    }
}

fn update_hovered_row_state(
    ad: AutonomyDial&,
    ui: const kui_ui::Ui&,
    base: u64,
    items: const AutonomyAction[:],
) {
    ad.has_hovered_row = false;
    ad.hovered_row.resize(0);
    var idx: i64 = 0;
    while idx < items.len {
        let aid = items[idx].id;
        if ui.is_hovered(row_item_eid(base, false, aid))
            || ui.is_hovered(pin_btn_eid(base, false, aid))
            || ui.is_hovered(row_item_eid(base, true, aid))
            || ui.is_hovered(pin_btn_eid(base, true, aid))
        {
            ad.has_hovered_row = true;
            ad.hovered_row = aid;
            return;
        }
        idx += 1;
    }
}

fn update_interactions(ad: AutonomyDial&, ui: kui_ui::Ui&, base: u64, zh: bool, rm: bool) {
    let seg_b = ui.bounds_of(seg_bar_eid(base));

    // 1. Direct-touch pointer drag-scrubbing across the 3-stop selector (`primitives/direct_touch.k`)
    var saw_mouse_down = false;
    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        match ev.kind {
            MouseDown => {
                if ev.button == 1 && seg_b.size.width > 4.0 && seg_b.contains(kui_ui::point(ev.x, ev.y)) {
                    saw_mouse_down = true;
                    begin_scrub(ad, seg_b, ev.x, rm);
                }
            },
            MouseMove => {
                if ad.scrub_active {
                    move_scrub(ad, seg_b, ev.x, rm);
                }
            },
            MouseUp => {
                if ev.button == 1 && ad.scrub_active {
                    end_scrub(ad, ev.cancelled, rm);
                }
            },
            KeyDown => {
                let kname = ui.event_key_name(ev);
                if kname == "Escape" {
                    if ad.scrub_active {
                        end_scrub(ad, true, rm);
                    } else if ad.has_toast {
                        ad.has_toast = false;
                    } else if is_dial_focused(ui, base, ad.actions) {
                        ui.clear_focus();
                    }
                } else if is_dial_focused(ui, base, ad.actions) {
                    if kname == "Left" || kname == "ArrowLeft" || kname == "Up" || kname == "ArrowUp" {
                        let cur_idx = level_index(ad.level);
                        let next_lv = level_from_index(max(0, cur_idx - 1));
                        let seg_focused = is_any_seg_focused(ui, base);
                        set_level_with_motion(ad, next_lv, rm);
                        if seg_focused {
                            ui.set_focus(seg_level_eid(base, next_lv), true);
                        }
                    } else if kname == "Right" || kname == "ArrowRight" || kname == "Down" || kname == "ArrowDown" {
                        let cur_idx = level_index(ad.level);
                        let next_lv = level_from_index(min(2, cur_idx + 1));
                        let seg_focused = is_any_seg_focused(ui, base);
                        set_level_with_motion(ad, next_lv, rm);
                        if seg_focused {
                            ui.set_focus(seg_level_eid(base, next_lv), true);
                        }
                    }
                }
            },
            _ => {},
        }
        ev_i += 1;
    }

    if ad.scrub_active && !saw_mouse_down && !ui.mouse_down_left {
        end_scrub(ad, false, rm);
    }

    // 2. Segment clicks (pointer click or keyboard Return/Space activation)
    let lv_eids: u64[3] = [
        seg_level_eid(base, AutonomyLevel.AlwaysAsk),
        seg_level_eid(base, AutonomyLevel.IfRisky),
        seg_level_eid(base, AutonomyLevel.FullAuto),
    ];
    var seg_i: i64 = 0;
    while seg_i < 3 {
        if ui.was_clicked(lv_eids[seg_i]) {
            if ad.suppress_seg_click {
                ad.suppress_seg_click = false;
            } else {
                set_level_with_motion(ad, level_from_index(seg_i), rm);
            }
        }
        seg_i += 1;
    }
    if !ad.scrub_active && ui.clicked_eid == 0 {
        ad.suppress_seg_click = false;
    }

    // 3. Per-action padlock button clicks (pointer click or keyboard Return/Space activation)
    process_pin_clicks(ad, ui, base, zh, rm);

    // 4. Hover row tracking
    update_hovered_row_state(ad, ui, base, ad.actions);
}

// --- Row Slide Sampler ---

fn sample_row_move_dy(
    moves: DialRowMove[..24]&,
    ui: kui_ui::Ui&,
    action_id: const u8[:],
    rm: bool,
) -> f32 {
    if rm { return 0.0; }
    let idx = find_row_move_idx(moves, action_id);
    if idx < 0 { return 0.0; }
    let dy, moving = moves[idx].slide.value(rm);
    if moving { ui.request_animation_frame(); }
    dy
}

// --- Sub-View Builders (libtcc -O2 safe helpers) ---

fn build_risk_pill(
    ui: kui_ui::Ui&,
    risk: AutonomyActionRisk,
    p: kui::ProPalette,
) -> kui_ui::El, bool {
    match risk {
        Safe => {
            return kui_ui::div(ui), false;
        },
        Risky => {
            let rbg = if p.dark {
                kgpui::hsla(26.0 / 360.0, 0.96, 0.49, 0.16)
            } else {
                kgpui::hsla(37.0 / 360.0, 1.0, 0.50, 0.16)
            };
            let rfg = if p.dark { kui_ui::rgb(0xffb35c) } else { kui_ui::rgb(0xb25e00) };
            let pill = kui_ui::div(ui)
                .h(18.0)
                .pl(4.5)
                .pr(6.0)
                .flex_none()
                .rounded(4.0)
                .bg(rbg)
                .flex_row()
                .items_center()
                .gap(3.0)
                .child(warn_triangle_icon(ui, 12.0, rfg))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Risky", "有风险"))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(rfg)
                        .whitespace_nowrap(),
                );
            return pill, true;
        },
        Destructive => {
            let dbg = if p.dark {
                kgpui::hsla(5.0 / 360.0, 1.0, 0.57, 0.17)
            } else {
                kgpui::hsla(10.0 / 360.0, 0.96, 0.48, 0.10)
            };
            let dfg = if p.dark { kui_ui::rgb(0xff8a7a) } else { kui_ui::rgb(0xc4320a) };
            let pill = kui_ui::div(ui)
                .h(18.0)
                .pl(4.5)
                .pr(6.0)
                .flex_none()
                .rounded(4.0)
                .bg(dbg)
                .flex_row()
                .items_center()
                .gap(3.0)
                .child(danger_diamond_icon(ui, 12.0, dfg))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Destructive", "破坏性"))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(dfg)
                        .whitespace_nowrap(),
                );
            return pill, true;
        },
    }
}

fn build_action_row(
    ui: kui_ui::Ui&,
    base: u64,
    act: const AutonomyAction&,
    is_locked: bool,
    in_ask: bool,
    narrow: bool,
    dy_offset: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    let row_eid = row_item_eid(base, in_ask, act.id);
    let pin_eid = pin_btn_eid(base, in_ask, act.id);
    let pin_hov = ui.is_hovered(pin_eid);
    let pin_focused = ui.is_focus_visible(pin_eid);
    let is_hovered = ui.is_hovered(row_eid) || pin_hov;

    let hov_t = kui::pro_snappy(ui, row_hov_eid(base, in_ask, act.id), is_hovered);
    let pin_pressed = ui.control_pressed(pin_eid);
    let pin_down = kui::pro_snappy(ui, pin_prs_eid(base, in_ask, act.id), pin_pressed);

    let wash_bg = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.04)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.03)
    };
    let row_bg = kui::pro_mix_color(kgpui::transparent_black(), wash_bg, hov_t);

    // Bare `pro_app_artwork(app, 16.5)` with `pro_icon(act.icon, 15.0, p.muted)` fallback (`autonomy_dial.rs` L704-724)
    var icon_child = kui::pro_icon(ui, act.icon, 15.0, p.muted);
    if act.has_app && act.app.len > 0 {
        let art_el, ok = dial_app_artwork(ui, act.app, 16.5, p.ink);
        if ok {
            icon_child = art_el;
        }
    }
    let icon_box = kui_ui::div(ui)
        .size(17.0)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .child(icon_child);

    let label_str = localized_action_label(ui, act);
    let risk_el, has_risk = build_risk_pill(ui, act.risk, p);

    var title_row = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_row()
        .items_center()
        .gap(7.0)
        .child(
            kui_ui::text_el(ui, label_str)
                .text_size(13.0)
                .text_color(p.ink)
                .truncate()
                .min_w_0(),
        );
    if has_risk {
        title_row = title_row.child(risk_el);
    }

    var text_col = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_col()
        .child(title_row);

    if !narrow && act.has_detail && act.detail.len > 0 {
        let det_str = localized_action_detail(ui, act);
        text_col = text_col.child(
            kui_ui::text_el(ui, det_str)
                .text_size(11.5)
                .line_height(15.0)
                .text_color(p.muted)
                .truncate()
                .min_w_0(),
        );
    }

    // Padlock button (`autonomy_dial.rs` L788-810 & L899-957)
    // Unlocked padlocks remain completely hidden (`opacity = 0.0`) until row hover or focus.
    let show_pin = is_locked || is_hovered;
    let pin_color = if act.red_line {
        p.red_ink
    } else if is_locked {
        p.muted
    } else {
        p.faint
    };
    let pin_alpha = if is_locked { 1.0 } else { hov_t };
    let eff_pin_opacity: f32 = if pin_hov || pin_focused {
        1.0
    } else if show_pin {
        max(0.18, pin_alpha)
    } else {
        pin_alpha
    };

    var pin_aria: u8[..160] = [];
    if is_locked {
        pin_aria.append(str(
            label_str,
            ": ",
            kui::tr(ui, "always asks — unlock", "始终询问 — 点击解锁"),
        ));
    } else {
        pin_aria.append(str(
            kui::tr(ui, "Always ask before", "设为始终询问"),
            ": ",
            label_str,
        ));
    }

    let pin_side = 16.0 * (1.0 - 0.08 * pin_down);
    let pin_btn = kui_ui::div(ui)
        .id_u64(pin_eid)
        .role(kgpui::Role.Button)
        .aria_label(pin_aria)
        .tab_index(0)
        .size(28.0)
        .flex_none()
        .rounded(6.0)
        .opacity(eff_pin_opacity)
        .bg(if pin_hov { p.chip } else { kgpui::transparent_black() })
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(
            kui_ui::div(ui)
                .relative()
                .top(0.5 * pin_down)
                .child(padlock_icon(ui, pin_side, is_locked, pin_color)),
        );

    kui_ui::div(ui)
        .id_u64(row_eid)
        .relative()
        .top(dy_offset)
        .w_full()
        .min_w_0()
        .min_h(32.0)
        .pl(6.0)
        .pr(4.0)
        .rounded(6.0)
        .bg(row_bg)
        .flex_row()
        .items_center()
        .gap(11.0)
        .child(icon_box)
        .child(text_col)
        .child(pin_btn)
}

fn build_group_list(
    ui: kui_ui::Ui&,
    base: u64,
    items: const AutonomyAction[:],
    cur_level: AutonomyLevel,
    pinned: const DialIdKey[:],
    moves: DialRowMove[..24]&,
    in_ask_group: bool,
    group_count: i64,
    narrow: bool,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var list_col = kui_ui::div(ui).w_full().min_w_0().flex_col();

    var idx: i64 = 0;
    while idx < items.len {
        let act .= items[idx];
        let act_ask = asks_first(act, cur_level, pinned);
        let in_this_group = if in_ask_group { act_ask } else { !act_ask };
        let phase_id = if in_ask_group {
            ask_fold_phase_eid(base, act.id)
        } else {
            auto_fold_phase_eid(base, act.id)
        };
        let fold_id = if in_ask_group {
            ask_fold_eid(base, act.id)
        } else {
            auto_fold_eid(base, act.id)
        };
        let amt = kui::pro_phase(ui, phase_id, in_this_group, 0.24, 0.24);
        if in_this_group || amt > 0.002 {
            let is_locked = act.red_line || id_set_contains(pinned, act.id);
            let dy_offset = sample_row_move_dy(moves, ui, act.id, rm);
            let row_el = build_action_row(ui, base, act, is_locked, in_ask_group, narrow, dy_offset, p);
            let wrap = kui_ui::div(ui).w_full().min_w_0().flex_col().child(row_el);
            list_col = list_col.child(kui::pro_fold(ui, fold_id, amt, 32.0, wrap));
        }
        idx += 1;
    }

    let empty_show = group_count == 0;
    let emp_phase_id = if in_ask_group { ask_empty_phase_eid(base) } else { auto_empty_phase_eid(base) };
    let emp_fold_id = if in_ask_group { ask_empty_eid(base) } else { auto_empty_eid(base) };
    let emp_amt = kui::pro_phase(ui, emp_phase_id, empty_show, 0.24, 0.24);
    if empty_show || emp_amt > 0.002 {
        let emp_txt: const u8[:] = if in_ask_group {
            kui::tr(ui, "Everything runs automatically", "全部动作均自动执行")
        } else {
            kui::tr(ui, "Nothing runs without asking", "所有操作均需先征得你同意")
        };
        let emp_box = kui_ui::div(ui)
            .w_full()
            .min_h(30.0)
            .mt(2.0)
            .mb(2.0)
            .px_pad(10.0)
            .rounded(6.0)
            .bg(p.chip)
            .flex_row()
            .items_center()
            .justify_center()
            .child(
                kui_ui::text_el(ui, emp_txt)
                    .text_size(12.0)
                    .text_color(p.muted),
            );
        list_col = list_col.child(kui::pro_fold(ui, emp_fold_id, emp_amt, 32.0, emp_box));
    }

    list_col
}

fn build_count_pill(
    ui: kui_ui::Ui&,
    cnt_eid: u64,
    count_val: i64,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let shown_f, dy_n = kui::pro_rolling_value(ui, cnt_eid, count_val);
    let shown_i = floor(shown_f + 0.5) as i64;
    var cnt_buf: u8[..16] = [];
    cnt_buf.append(str(shown_i));

    kui_ui::div(ui)
        .min_w(17.0)
        .h(17.0)
        .px_pad(4.5)
        .rounded(4.0)
        .bg(if p.dark { p.logo_tile } else { card_bg })
        .border_1()
        .border_color(p.line_strong)
        .overflow_hidden()
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, cnt_buf)
                .relative()
                .top(dy_n)
                .text_size(10.5)
                .font_medium()
                .text_color(p.text)
                .whitespace_nowrap(),
        )
}

fn build_segmented_selector(
    ui: kui_ui::Ui&,
    base: u64,
    cur_level: AutonomyLevel,
    narrow: bool,
    card_bg: kgpui::Hsla,
    seg_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let bar_eid = seg_bar_eid(base);
    let active_eid = seg_level_eid(base, cur_level);
    let bar_b = ui.bounds_of(bar_eid);
    let act_b = ui.bounds_of(active_eid);
    let has_pill_bounds = bar_b.size.width >= 1.0 && act_b.size.height >= 1.0;

    var strip = kui_ui::div(ui)
        .id_u64(bar_eid)
        .role(kgpui::Role.RadioGroup)
        .aria_label(kui::tr(ui, "Autonomy level", "自主等级"))
        .relative()
        .w_full()
        .min_w_0()
        .p(2.5)
        .rounded(8.0)
        .bg(seg_bg)
        .overflow_hidden()
        .flex_row()
        .items_center()
        .gap(2.0)
        .cursor_ew_resize()
        .child(kui::pro_pill_indicator(
            ui,
            bar_eid,
            active_eid,
            6.0,
            card_bg,
            p.line_strong,
            true,
        ));

    let seg_pad_x: f32 = if narrow { 4.0 } else { 8.0 };
    let seg_fs: f32 = if narrow { 11.0 } else { 12.0 };

    var idx: i64 = 0;
    while idx < 3 {
        let lv = level_from_index(idx);
        let selected = lv == cur_level;
        let seg_eid = seg_level_eid(base, lv);
        let lbl = level_label(ui, lv);
        let hovered = ui.is_hovered(seg_eid);
        let fg = if selected { p.strong } else if hovered { p.ink } else { p.text };

        var lbl_el = kui_ui::text_el(ui, lbl)
            .text_size(seg_fs)
            .font_medium()
            .text_color(fg)
            .whitespace_nowrap();
        if narrow {
            lbl_el = lbl_el.truncate().min_w_0();
        }

        var btn = kui_ui::div(ui)
            .id_u64(seg_eid)
            .role(kgpui::Role.RadioButton)
            .aria_label(lbl)
            .checked(selected)
            .tab_index(if selected { 0 } else { -1 })
            .relative()
            .flex_1()
            .min_w_0()
            .h(26.0)
            .px_pad(seg_pad_x)
            .rounded(6.0)
            .flex_row()
            .items_center()
            .justify_center()
            .cursor_pointer()
            .focus_ring(p.focus);

        if selected && !has_pill_bounds {
            btn = btn
                .bg(card_bg)
                .border_1()
                .border_color(p.line_strong)
                .shadow_sm();
        }

        strip = strip.child(btn.child(lbl_el));
        idx += 1;
    }

    strip
}

// --- Main Render Entry Points ---

fn render(ad: AutonomyDial&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = is_chinese(ui);
    let now = kui_ui::now_secs();
    if ad.started_at < 0.0 || now < ad.started_at {
        ad.started_at = now;
    }
    let elapsed_secs = max(0.0, (now - ad.started_at) as f32);
    let base = kui_ui::eid_hash(if ad.id_buf.len > 0 { ad.id_buf } else { "autonomy-dial" });
    let avail_w = max(160.0, ui.viewport_w - 32.0);

    // 1. Loading skeleton state (`autonomy_dial.rs` L966-993)
    if ad.loading {
        if !rm { ui.request_animation_frame(); }
        let phase: f32 = if rm { 0.5 } else { frac_f32(elapsed_secs * 0.5) };
        let bar_max = max(80.0, min(400.0, avail_w) - 34.0);
        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .min_w_0()
            .py_pad(24.0)
            .px_pad(16.0)
            .flex_row()
            .justify_center()
            .child(
                kui_ui::div(ui)
                    .id_u64(loading_eid(base))
                    .w_full()
                    .max_w(400.0)
                    .min_w_0()
                    .p(16.0)
                    .rounded(12.0)
                    .bg(p.card)
                    .border_1()
                    .border_color(p.line)
                    .shadow(dial_card_shadow(p.dark))
                    .flex_col()
                    .gap(12.0)
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(160.0, bar_max), 16.0, 5.0, phase))
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(360.0, bar_max), 28.0, 6.0, phase))
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(360.0, bar_max), 160.0, 8.0, phase)),
            );
    }

    // 2. Empty state (`autonomy_dial.rs` L995-1011)
    if ad.empty || ad.actions.len == 0 {
        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .min_w_0()
            .child(
                kui_ui::div(ui)
                    .id_u64(empty_eid(base))
                    .w_full()
                    .min_w_0()
                    .child(kui::pro_empty_state(
                        ui,
                        kui::ProIcon.Sliders,
                        kui::tr(ui, "No agent actions configured", "暂未配置智能体动作"),
                        kui::tr(
                            ui,
                            "Provide actions to preview which operations run automatically at each autonomy level.",
                            "传入智能体可执行动作列表，以实时预览不同自主等级下的审批边界。",
                        ),
                    )),
            );
    }

    // 3. Process interactions (direct_touch scrub, clicks, keyboard, hover)
    update_interactions(ad, ui, base, zh, rm);
    if ad.scrub_active {
        ui.request_animation_frame();
    }

    // 4. Responsive width sensing (`narrow` at `cw < 340.0`)
    let card_b = ui.bounds_of(card_eid(base));
    let cw: f32 = if card_b.size.width > 20.0 {
        min(card_b.size.width, avail_w)
    } else {
        min(CARD_MAX_W, avail_w)
    };
    ad.measured_width = cw;
    let narrow = cw < NARROW_BREAKPOINT;

    // 5. Visual palette tokens (`autonomy_dial.rs` L1016-1025)
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };
    let seg_unselected_bg = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.08)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.055)
    };

    let title_str = localized_title(ui, ad);
    let sub_str = localized_subtitle(ui, ad);
    let auto_count, ask_count = ad.partition_counts();

    let seg_strip = build_segmented_selector(ui, base, ad.level, narrow, card_bg, seg_unselected_bg, p);
    let auto_list = build_group_list(
        ui, base, ad.actions, ad.level, ad.pinned, ad.row_moves, false, auto_count, narrow, rm, p,
    );
    let ask_list = build_group_list(
        ui, base, ad.actions, ad.level, ad.pinned, ad.row_moves, true, ask_count, narrow, rm, p,
    );

    let card = kui_ui::div(ui)
        .id_u64(card_eid(base))
        .w_full()
        .max_w(CARD_MAX_W)
        .min_w_0()
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line)
        .shadow(dial_card_shadow(p.dark))
        .overflow_hidden()
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .px_pad(16.0)
                .pt(16.0)
                .flex_row()
                .items_center()
                .gap(10.0)
                .child(sparkle_header_icon(ui, 15.0, p.blue))
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_col()
                        .gap(1.0)
                        .child(
                            kui_ui::text_el(ui, title_str)
                                .text_size(13.5)
                                .font_medium()
                                .line_height(19.0)
                                .text_color(p.strong)
                                .truncate()
                                .min_w_0(),
                        )
                        .child(
                            kui_ui::text_el(ui, sub_str)
                                .text_size(12.0)
                                .line_height(16.0)
                                .text_color(p.muted)
                                .truncate()
                                .min_w_0(),
                        ),
                ),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .px_pad(16.0)
                .pt(15.0)
                .pb(17.0)
                .child(seg_strip),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .px_pad(10.0)
                .pt(14.0)
                .pb(12.0)
                .border_t_1()
                .border_color(p.line)
                .flex_col()
                .gap(14.0)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .min_w_0()
                        .flex_col()
                        .gap(4.0)
                        .child(
                            kui_ui::div(ui)
                                .px_pad(6.0)
                                .flex_row()
                                .items_center()
                                .gap(6.0)
                                .child(
                                    kui_ui::text_el(ui, kui::tr(ui, "Runs on its own", "自主运行"))
                                        .text_size(12.0)
                                        .text_color(p.muted),
                                )
                                .child(build_count_pill(ui, cnt_auto_eid(base), auto_count, card_bg, p)),
                        )
                        .child(auto_list),
                )
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .min_w_0()
                        .flex_col()
                        .gap(4.0)
                        .child(
                            kui_ui::div(ui)
                                .px_pad(6.0)
                                .flex_row()
                                .items_center()
                                .gap(6.0)
                                .child(
                                    kui_ui::text_el(ui, kui::tr(ui, "Asks you first", "先询问你"))
                                        .text_size(12.0)
                                        .text_color(p.muted),
                                )
                                .child(build_count_pill(ui, cnt_ask_eid(base), ask_count, card_bg, p)),
                        )
                        .child(ask_list),
                ),
        );

    let a11y_label = kui::tr(
        ui,
        "Agent autonomy level and action locks",
        "智能体自主等级与动作锁定设置",
    );

    var root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(a11y_label)
        .tab_index(0)
        .relative()
        .w_full()
        .min_w_0()
        .py_pad(24.0)
        .px_pad(16.0)
        .flex_col()
        .items_center()
        .justify_center()
        .border_1()
        .border_color(kgpui::transparent_black())
        .rounded(14.0)
        .focus_ring(p.focus)
        .child(card);

    // Floating red-line policy toast (`pro_timed_toast`, hover-pauses, auto-expires at 2.60s)
    if ad.has_toast {
        let active = ad.has_active_toast();
        if !active {
            ad.has_toast = false;
        } else {
            let msg: const u8[:] = if ad.toast_is_redline {
                kui::tr(
                    ui,
                    "Red-line policy: this action always asks first",
                    "红线安全策略：此操作必须始终询问确认",
                )
            } else {
                ad.toast_msg
            };
            let toast_el = kui::pro_timed_toast(ui, toast_eid(base), ad.toast_timer, msg)
                .max_w(max(120.0, ui.viewport_w - 32.0))
                .overflow_hidden()
                .overlay();
            root = root.child(toast_el);
        }
    }

    root
}

// Legacy argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, ad: AutonomyDial&) -> kui_ui::El {
    render(ad, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: AutonomyDial[16] = [AutonomyDial {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("autonomy-dial"); }
    buf48(str("autonomy-dial-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let ad .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        ad = new(sid);
    }
    ad.render(ui)
}
