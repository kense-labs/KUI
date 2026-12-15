// ScheduledRuns — Weekly session-quota task packer with gap filling, multi-session task splitting,
// Auto/Manual mode switch, agent crew filtering, manual slot placement, diagonal blocked hatching,
// task inspector presence, and staggered fly-in motion.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, ARIA, and interaction pure-K port of:
//   - registry/src/components/scheduled_runs.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs ("scheduled-runs")

namespace kui_scheduled_runs;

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
import primitives.brand_mark;
import primitives.control;
import primitives.family;
import primitives.pro_icons;
import components.pro_chrome;

// --- Constants & Capacity Limits ---

const BOARD_MAX_W: f32 = 816.0;
const STACK_W: f32 = 220.0;
const CELL_H: f32 = 156.0;
const CARD_H: f32 = 62.0;
const MAX_CARDS_PER_SESSION: i64 = 2;

const PACK_WINDOW_SECS: f32 = 0.85;
const TOAST_LIFETIME_SECS: f64 = 2.60;

const MAX_DAYS: i64 = 14;
const MAX_SESSIONS: i64 = 12;
const MAX_SLOTS: i64 = 168;
const MAX_TASKS: i64 = 64;
const MAX_PARTS: i64 = 128;
const MAX_CREW: i64 = 16;
const MAX_EVENTS: i64 = 32;

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:scheduled_runs:slot0",  "demo:scheduled_runs:slot1",
    "demo:scheduled_runs:slot2",  "demo:scheduled_runs:slot3",
    "demo:scheduled_runs:slot4",  "demo:scheduled_runs:slot5",
    "demo:scheduled_runs:slot6",  "demo:scheduled_runs:slot7",
    "demo:scheduled_runs:slot8",  "demo:scheduled_runs:slot9",
    "demo:scheduled_runs:slot10", "demo:scheduled_runs:slot11",
    "demo:scheduled_runs:slot12", "demo:scheduled_runs:slot13",
    "demo:scheduled_runs:slot14", "demo:scheduled_runs:slot15",
];

// --- ElementId Helpers (matching `pro_eid(&self.id, ...)` in scheduled_runs.rs) ---

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "scheduled-runs" })
}

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn eid_pair(base: u64, prefix: const u8[:], key: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_child(base, prefix), key)
}

fn load_week_eid(base: u64) -> u64 { eid_key(base, "load-week") }
fn crew_group_eid(base: u64) -> u64 { eid_key(base, "crew") }
fn crew_eid(base: u64, agent: const u8[:]) -> u64 { eid_pair(base, "crew", agent) }
fn crew_dim_eid(base: u64, agent: const u8[:]) -> u64 { eid_pair(base, "crew-dim", agent) }
fn modes_eid(base: u64) -> u64 { eid_key(base, "modes") }
fn mode_auto_eid(base: u64) -> u64 { eid_key(base, "mode-auto") }
fn mode_manual_eid(base: u64) -> u64 { eid_key(base, "mode-manual") }
fn add_task_eid(base: u64) -> u64 { eid_key(base, "add-task") }
fn rebalance_eid(base: u64) -> u64 { eid_key(base, "rebalance-btn") }
fn tasks_cnt_eid(base: u64) -> u64 { eid_key(base, "srn-tasks-cnt") }
fn left_stack_eid(base: u64) -> u64 { eid_key(base, "left-stack") }
fn stack_scroll_eid(base: u64) -> u64 { eid_key(base, "stack-scroll") }
fn all_sched_chk_eid(base: u64) -> u64 { eid_key(base, "all-sched-chk") }
fn week_col_eid(base: u64) -> u64 { eid_key(base, "week-col") }
fn stack_card_eid(base: u64, task_id: const u8[:]) -> u64 { eid_pair(base, "stk", task_id) }
fn close_insp_eid(base: u64) -> u64 { eid_key(base, "close-insp") }
fn insp_pop_eid(base: u64) -> u64 { eid_key(base, "insp-pop") }
fn insp_bar_eid(base: u64) -> u64 { eid_key(base, "insp-bar") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "srn-toast") }
fn board_box_eid(base: u64) -> u64 { eid_key(base, "srn-board-box") }

fn day_hdr_eid(base: u64, d_idx: i64) -> u64 {
    kui_ui::eid_index(eid_key(base, "day-hdr"), d_idx)
}

fn cell_eid(base: u64, d_idx: i64, s_idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_index(eid_key(base, "cell"), d_idx), s_idx)
}

fn dglow_eid(base: u64, d_idx: i64, s_idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_index(eid_key(base, "dglow"), d_idx), s_idx)
}

fn sbar_eid(base: u64, d_idx: i64, s_idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_index(eid_key(base, "sbar"), d_idx), s_idx)
}

fn chip_eid(base: u64, task_id: const u8[:], d_idx: i64, s_idx: i64, part_num: i64) -> u64 {
    let k1 = eid_pair(base, "chip", task_id);
    let k2 = kui_ui::eid_index(kui_ui::eid_index(k1, d_idx), s_idx);
    kui_ui::eid_index(k2, part_num)
}

// --- UTF-8 Safe Bounded Buffers, String, Alignment & Shadow Helpers ---

fn utf8_clip(src: const u8[:], cap: i64) -> i64 {
    var n = min(src.len, cap);
    while n > 0 && n < src.len && (src[n] & 0xc0) == 0x80 {
        n -= 1;
    }
    n
}

fn buf16(src: const u8[:]) -> u8[..16] {
    var out: u8[..16] = [];
    let n = utf8_clip(src, 16);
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

fn to_ascii_upper_buf32(src: const u8[:]) -> u8[..32] {
    var out: u8[..32] = [];
    let n = utf8_clip(src, 32);
    var idx: i64 = 0;
    while idx < n {
        let ch = src[idx];
        if ch >= 'a' && ch <= 'z' {
            out.push(ch - 32);
        } else {
            out.push(ch);
        }
        idx += 1;
    }
    out
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn tr_zh(zh: bool, en: const u8[:], zh_s: const u8[:]) -> const u8[:] {
    if zh { zh_s } else { en }
}

fn items_baseline(el: kui_ui::El) -> kui_ui::El {
    el.ui.nodes[el.idx].style.align_items = kui_ui::Align.Baseline;
    el
}

// Card elevation shadow matching `pro_card_shadow(p.dark)` in `pro_chrome.rs`.
fn srn_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn fmt_count_u8(n: i64) -> u8[..24] {
    var out: u8[..24] = [];
    format(out, max(0, n));
    out
}

fn fmt_pct_u8(n: i64) -> u8[..24] {
    var out: u8[..24] = [];
    format(out, max(0, n), "%");
    out
}

fn fmt_part_u8(part_n: i64, total_n: i64) -> u8[..24] {
    var out: u8[..24] = [];
    format(out, part_n, "/", total_n);
    out
}

fn fmt_tasks_cnt_u8(n: i64, suffix: const u8[:]) -> u8[..48] {
    var out: u8[..48] = [];
    format(out, max(0, n));
    let rem = 48 - out.len;
    let sn = utf8_clip(suffix, rem);
    if sn > 0 { out.append(suffix[0..sn]); }
    out
}

fn fmt_title_pct_aria(title: const u8[:], pct: i64) -> u8[..128] {
    var out: u8[..128] = [];
    let tn = utf8_clip(title, 110);
    if tn > 0 { out.append(title[0..tn]); }
    format(out, " (", max(0, pct), "%)");
    out
}

fn fmt_agent_detail(agent: const u8[:], detail: const u8[:]) -> u8[..160] {
    var out: u8[..160] = [];
    let an = utf8_clip(agent, 48);
    if an > 0 { out.append(agent[0..an]); }
    out.append(" · ");
    let rem = 160 - out.len;
    let dn = utf8_clip(detail, rem);
    if dn > 0 { out.append(detail[0..dn]); }
    out
}

fn fmt_queued_toast(prefix: const u8[:], title: const u8[:], usage: i64) -> u8[..160] {
    var out: u8[..160] = [];
    let pn = utf8_clip(prefix, 24);
    if pn > 0 { out.append(prefix[0..pn]); }
    out.append(": ");
    let tn = utf8_clip(title, 112);
    if tn > 0 { out.append(title[0..tn]); }
    format(out, " (", usage, "%)");
    out
}

fn fmt_insp_meta(agent: const u8[:], icon: const u8[:], usage: i64, where_s: const u8[:]) -> u8[..256] {
    var out: u8[..256] = [];
    let an = utf8_clip(agent, 48);
    if an > 0 { out.append(agent[0..an]); }
    out.append(" (");
    let icn = utf8_clip(icon, 24);
    if icn > 0 { out.append(icon[0..icn]); }
    format(out, ") · ", usage, "% → ");
    let rem = 256 - out.len;
    let wn = utf8_clip(where_s, rem);
    if wn > 0 { out.append(where_s[0..wn]); }
    out
}

fn fmt_cell_drop_aria(day_lbl: const u8[:], sess_lbl: const u8[:], zh: bool) -> u8[..96] {
    var out: u8[..96] = [];
    let lead = tr_zh(zh, "Place task in ", "将任务放入 ");
    let ln = utf8_clip(lead, 32);
    if ln > 0 { out.append(lead[0..ln]); }
    let dn = utf8_clip(day_lbl, 24);
    if dn > 0 { out.append(day_lbl[0..dn]); }
    out.push(' ');
    let sn = utf8_clip(sess_lbl, 16);
    if sn > 0 { out.append(sess_lbl[0..sn]); }
    out
}

fn key_is_escape(kn: const u8[:]) -> bool {
    kn == "Escape" || kn == "escape"
}

fn key_is_left(kn: const u8[:]) -> bool {
    kn == "Left" || kn == "ArrowLeft" || kn == "left" || kn == "arrowleft"
}

fn key_is_right(kn: const u8[:]) -> bool {
    kn == "Right" || kn == "ArrowRight" || kn == "right" || kn == "arrowright"
}

// --- Public Data Types & Builders (1:1 Rust Parity + Backwards Compatibility) ---

// Scheduling strategy of `ScheduledRuns`.
enum ScheduleMode {
    // Automatically packs backlog tasks into free session capacity and splits oversized tasks.
    Auto,
    // Keeps unbooked tasks in the stack so users can pick a card and place it into any free session.
    Manual,
}

// Backwards-compatible task spec struct (retained from legacy K API).
struct TaskSpec {
    title_en: const u8[:] = "",
    title_zh: const u8[:] = "",
    detail_en: const u8[:] = "",
    detail_zh: const u8[:] = "",
    agent: const u8[:] = "",
    icon: const u8[:] = "",
    usage: i64 = 0,
    booked_slot: i64 = -1,
}

// Backwards-compatible placed part struct (retained from legacy K API).
struct PlacedPart {
    task_idx: i64 = 0,
    slot: i64 = 0,
    usage: i64 = 0,
    part: i64 = 1,
    parts: i64 = 1,
    manual: bool = false,
}

// Coordinates `(day, session)` of one calendar execution window.
struct SessionSlot {
    day: i64 = 0,
    session: i64 = 0,
}

fn session_slot(day: i64, session: i64) -> SessionSlot {
    SessionSlot { day: day, session: session }
}

fn slot_new(day: i64, session: i64) -> SessionSlot {
    SessionSlot { day: day, session: session }
}

fn slot_eq(a: SessionSlot, b: SessionSlot) -> bool {
    a.day == b.day && a.session == b.session
}

fn slot_lt(a: SessionSlot, b: SessionSlot) -> bool {
    a.day < b.day || (a.day == b.day && a.session < b.session)
}

fn slot_ge(a: SessionSlot, b: SessionSlot) -> bool {
    !slot_lt(a, b)
}

// Column header descriptor for one day in `ScheduledRuns`.
struct ScheduleDay {
    name: u8[..32] = [],
    has_name_zh: bool = false,
    name_zh: u8[..32] = [],
    has_date: bool = false,
    date: u8[..16] = [],
}

fn day_new(name: const u8[:], date: const u8[:] = "") -> ScheduleDay {
    ScheduleDay {
        name: buf32(name),
        has_name_zh: false,
        name_zh: [],
        has_date: date.len > 0,
        date: buf16(date),
    }
}

fn with_name_zh(d: ScheduleDay, name_zh: const u8[:]) -> ScheduleDay {
    var out = d;
    out.has_name_zh = name_zh.len > 0;
    out.name_zh = buf32(name_zh);
    out
}

fn display_name(d: const ScheduleDay&, zh: bool) -> const u8[:] {
    if zh && d.has_name_zh { return d.name_zh; }
    d.name
}

// One queued or pre-booked agent task in `ScheduledRuns`.
struct ScheduledTask {
    id: u8[..48] = [],
    title: u8[..96] = [],
    has_title_zh: bool = false,
    title_zh: u8[..96] = [],
    has_detail: bool = false,
    detail: u8[..128] = [],
    has_detail_zh: bool = false,
    detail_zh: u8[..128] = [],
    agent: u8[..48] = [],
    icon: u8[..32] = [],
    usage: i64 = 1,
    has_booked_at: bool = false,
    booked_at: SessionSlot = SessionSlot {},
}

fn task_new(
    id: const u8[:],
    title: const u8[:],
    agent: const u8[:],
    icon: const u8[:],
    usage: i64,
) -> ScheduledTask {
    ScheduledTask {
        id: buf48(id),
        title: buf96(title),
        has_title_zh: false,
        title_zh: [],
        has_detail: false,
        detail: [],
        has_detail_zh: false,
        detail_zh: [],
        agent: buf48(agent),
        icon: buf32(icon),
        usage: max(1, usage),
        has_booked_at: false,
        booked_at: SessionSlot {},
    }
}

fn new(
    id: const u8[:],
    title: const u8[:],
    agent: const u8[:],
    icon: const u8[:],
    usage: i64,
) -> ScheduledTask {
    task_new(id, title, agent, icon, usage)
}

fn with_title_zh(task: ScheduledTask, title_zh: const u8[:]) -> ScheduledTask {
    var out = task;
    out.has_title_zh = title_zh.len > 0;
    out.title_zh = buf96(title_zh);
    out
}

fn with_detail(task: ScheduledTask, detail: const u8[:]) -> ScheduledTask {
    var out = task;
    out.has_detail = detail.len > 0;
    out.detail = buf128(detail);
    out
}

fn with_detail_zh(task: ScheduledTask, detail_zh: const u8[:]) -> ScheduledTask {
    var out = task;
    out.has_detail_zh = detail_zh.len > 0;
    out.detail_zh = buf128(detail_zh);
    out
}

fn with_booked_at(task: ScheduledTask, slot: SessionSlot) -> ScheduledTask {
    var out = task;
    out.has_booked_at = true;
    out.booked_at = slot;
    out
}

fn display_title(task: const ScheduledTask&, zh: bool) -> const u8[:] {
    if zh && task.has_title_zh { return task.title_zh; }
    task.title
}

fn display_detail(task: const ScheduledTask&, zh: bool) -> const u8[:], bool {
    if !task.has_detail { return "", false; }
    if zh && task.has_detail_zh { return task.detail_zh, true; }
    return task.detail, true;
}

// One placed task slice inside a specific `(day, session)` cell.
struct ScheduledPart {
    task_id: u8[..48] = [],
    slot: SessionSlot = SessionSlot {},
    usage: i64 = 0,
    part: i64 = 1,
    parts: i64 = 1,
    manual: bool = false,
}

// Result of packing a week of sessions via `plan_week`.
struct WeekPlan {
    parts: ScheduledPart[..128] = [],
    unscheduled_ids: u8[..48][..64] = [],
    no_room_ids: u8[..48][..64] = [],
}

// Typed events emitted by `ScheduledRuns`.
enum ScheduledRunsEvent {
    ModeChanged { mode: ScheduleMode },
    Scheduled { part_count: i64 },
    TaskPlaced { task_id: u8[..48], slot: SessionSlot },
    TaskAdded { task_id: u8[..48], title: u8[..96], usage: i64 },
    AgentFiltered { has_agent: bool, agent: u8[..48] },
}

struct CrewEntry {
    agent: u8[..48] = [],
    icon: u8[..32] = [],
}

// --- Dynamic Packing Algorithm (1:1 Rust `plan_week` & `allocate_across_slots`, L210-401) ---

fn append_id(list: u8[..48][..64]&, id_val: u8[..48]) {
    if list.len >= MAX_TASKS { return; }
    let next_n = list.len + 1;
    list.resize(next_n, buf48(""));
    list[next_n - 1] = id_val;
}

fn append_part(list: ScheduledPart[..128]&, pt: ScheduledPart) {
    if list.len >= MAX_PARTS { return; }
    let next_n = list.len + 1;
    list.resize(next_n, ScheduledPart {});
    list[next_n - 1] = pt;
}

fn id_in_list(list: const u8[..48][:], target: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < list.len {
        if bytes_eq(list[idx], target) { return true; }
        idx += 1;
    }
    false
}

fn allocate_across_slots(
    needed: i64,
    cap: i64,
    min_piece: i64,
    single_slot_only: bool,
    slots: const SessionSlot[:],
    num_sessions: i64,
    used_arr: const i64[:],
    cards_arr: const i64[:],
    out_slots: SessionSlot[..168]&,
    out_amts: i64[..168]&,
) -> bool {
    out_slots.resize(0, SessionSlot {});
    out_amts.resize(0, 0);

    if single_slot_only {
        var ci: i64 = 0;
        while ci < slots.len {
            let sl = slots[ci];
            let linear = sl.day * num_sessions + sl.session;
            if linear >= 0 && linear < used_arr.len {
                let avail = max(0, cap - used_arr[linear]);
                if cards_arr[linear] < MAX_CARDS_PER_SESSION && avail >= needed {
                    out_slots.resize(1, SessionSlot {});
                    out_slots[0] = sl;
                    out_amts.resize(1, 0);
                    out_amts[0] = needed;
                    return true;
                }
            }
            ci += 1;
        }
        return false;
    }

    var rem = needed;
    var ci: i64 = 0;
    while ci < slots.len {
        if rem <= 0 { break; }
        let sl = slots[ci];
        let linear = sl.day * num_sessions + sl.session;
        if linear >= 0 && linear < used_arr.len {
            let avail = max(0, cap - used_arr[linear]);
            if cards_arr[linear] >= MAX_CARDS_PER_SESSION || avail < min_piece {
                ci += 1;
                continue;
            }
            var take = min(rem, avail);
            if rem > take && rem - take < min_piece {
                let adjusted = max(0, rem - min_piece);
                if adjusted < min_piece {
                    ci += 1;
                    continue;
                }
                take = adjusted;
            }
            if out_slots.len < MAX_SLOTS {
                let next_n = out_slots.len + 1;
                out_slots.resize(next_n, SessionSlot {});
                out_slots[next_n - 1] = sl;
                out_amts.resize(next_n, 0);
                out_amts[next_n - 1] = take;
            }
            rem -= take;
        }
        ci += 1;
    }
    rem == 0
}

// Pack `tasks` into arbitrary `num_days x num_sessions` quota-capped windows (`limit` per session, max 2 cards).
fn plan_week(
    tasks: const ScheduledTask[:],
    num_days: i64,
    num_sessions: i64,
    now: SessionSlot,
    limit: i64,
    min_piece: i64,
    mode: ScheduleMode,
) -> WeekPlan {
    var plan = WeekPlan {};
    if num_days <= 0 || num_sessions <= 0 {
        var ti: i64 = 0;
        while ti < tasks.len {
            append_id(plan.unscheduled_ids, tasks[ti].id);
            ti += 1;
        }
        return plan;
    }

    let cap = max(10, limit);
    let half_cap = max(1, cap / 2);
    let min_p = min(max(1, min_piece), half_cap);

    let total_slots = min(num_days * num_sessions, MAX_SLOTS);
    var ordered_slots: SessionSlot[..168] = [];
    ordered_slots.resize(total_slots, SessionSlot {});
    var oi: i64 = 0;
    var d_i: i64 = 0;
    while d_i < num_days && oi < total_slots {
        var s_i: i64 = 0;
        while s_i < num_sessions && oi < total_slots {
            ordered_slots[oi] = SessionSlot { day: d_i, session: s_i };
            oi += 1;
            s_i += 1;
        }
        d_i += 1;
    }

    var used_arr: i64[..168] = [];
    used_arr.resize(total_slots, 0);
    var cards_arr: i64[..168] = [];
    cards_arr.resize(total_slots, 0);

    var alloc_slots: SessionSlot[..168] = [];
    var alloc_amts: i64[..168] = [];
    var cand_order: SessionSlot[..168] = [];

    // 1. Place pre-booked / manually placed tasks first (spill across subsequent slots if > limit)
    var ti: i64 = 0;
    while ti < tasks.len {
        let task = tasks[ti];
        if !task.has_booked_at {
            ti += 1;
            continue;
        }
        let start_slot = task.booked_at;
        if start_slot.day < 0 || start_slot.day >= num_days
            || start_slot.session < 0 || start_slot.session >= num_sessions
        {
            ti += 1;
            continue;
        }
        let start_linear = start_slot.day * num_sessions + start_slot.session;
        if start_linear < 0 || start_linear >= total_slots {
            ti += 1;
            continue;
        }

        if slot_lt(start_slot, now) {
            let avail = max(0, cap - used_arr[start_linear]);
            let take = max(1, min(task.usage, avail));
            used_arr[start_linear] = min(cap, used_arr[start_linear] + take);
            cards_arr[start_linear] += 1;
            append_part(plan.parts, ScheduledPart {
                task_id: task.id,
                slot: start_slot,
                usage: take,
                part: 1,
                parts: 1,
                manual: true,
            });
            ti += 1;
            continue;
        }

        cand_order.resize(0, SessionSlot {});
        var ci: i64 = start_linear;
        while ci < total_slots {
            let n = cand_order.len + 1;
            cand_order.resize(n, SessionSlot {});
            cand_order[n - 1] = ordered_slots[ci];
            ci += 1;
        }
        ci = 0;
        while ci < start_linear {
            if slot_ge(ordered_slots[ci], now) {
                let n = cand_order.len + 1;
                cand_order.resize(n, SessionSlot {});
                cand_order[n - 1] = ordered_slots[ci];
            }
            ci += 1;
        }

        if allocate_across_slots(
            max(1, task.usage),
            cap,
            min_p,
            false,
            cand_order,
            num_sessions,
            used_arr,
            cards_arr,
            alloc_slots,
            alloc_amts,
        ) {
            let total_p = alloc_slots.len;
            var ai: i64 = 0;
            while ai < total_p {
                let sl = alloc_slots[ai];
                let amt = alloc_amts[ai];
                let lin = sl.day * num_sessions + sl.session;
                if lin >= 0 && lin < total_slots {
                    used_arr[lin] += amt;
                    cards_arr[lin] += 1;
                }
                append_part(plan.parts, ScheduledPart {
                    task_id: task.id,
                    slot: sl,
                    usage: amt,
                    part: ai + 1,
                    parts: total_p,
                    manual: true,
                });
                ai += 1;
            }
        } else {
            append_id(plan.unscheduled_ids, task.id);
        }
        ti += 1;
    }

    // 2. Handle unbooked backlog tasks
    var future_slots: SessionSlot[..168] = [];
    var fi: i64 = 0;
    while fi < total_slots {
        if slot_ge(ordered_slots[fi], now) {
            let n = future_slots.len + 1;
            future_slots.resize(n, SessionSlot {});
            future_slots[n - 1] = ordered_slots[fi];
        }
        fi += 1;
    }

    ti = 0;
    while ti < tasks.len {
        let task = tasks[ti];
        if task.has_booked_at {
            ti += 1;
            continue;
        }
        if mode == ScheduleMode.Manual {
            append_id(plan.unscheduled_ids, task.id);
            ti += 1;
            continue;
        }
        let single_only = task.usage <= cap;
        if allocate_across_slots(
            max(1, task.usage),
            cap,
            min_p,
            single_only,
            future_slots,
            num_sessions,
            used_arr,
            cards_arr,
            alloc_slots,
            alloc_amts,
        ) {
            let total_p = alloc_slots.len;
            var ai: i64 = 0;
            while ai < total_p {
                let sl = alloc_slots[ai];
                let amt = alloc_amts[ai];
                let lin = sl.day * num_sessions + sl.session;
                if lin >= 0 && lin < total_slots {
                    used_arr[lin] += amt;
                    cards_arr[lin] += 1;
                }
                append_part(plan.parts, ScheduledPart {
                    task_id: task.id,
                    slot: sl,
                    usage: amt,
                    part: ai + 1,
                    parts: total_p,
                    manual: false,
                });
                ai += 1;
            }
        } else {
            append_id(plan.unscheduled_ids, task.id);
            append_id(plan.no_room_ids, task.id);
        }
        ti += 1;
    }

    plan
}

// --- Default Week Data (1:1 Rust `default_days` & `default_weekly_tasks`, L1885-1979) ---

fn default_days() -> ScheduleDay[..14] {
    var out: ScheduleDay[..14] = [];
    out.resize(3, ScheduleDay {});
    out[0] = day_new("Tue", "27").with_name_zh("周二");
    out[1] = day_new("Wed", "28").with_name_zh("周三");
    out[2] = day_new("Thu", "29").with_name_zh("周四");
    out
}

fn default_sessions() -> u8[..16][..12] {
    var out: u8[..16][..12] = [];
    out.resize(3, buf16(""));
    out[0] = buf16("07:00");
    out[1] = buf16("12:00");
    out[2] = buf16("17:00");
    out
}

fn default_weekly_tasks() -> ScheduledTask[..64] {
    var out: ScheduledTask[..64] = [];
    out.resize(9, ScheduledTask {});

    // Completed past session on Tue 07:00
    out[0] = task_new("metrics", "Weekly metrics report", "Gemini CLI", "gemini", 55)
        .with_title_zh("周度核心指标周报")
        .with_detail("Compiled retention & MRR cohorts")
        .with_detail_zh("汇总留存率与经常性收入队列")
        .with_booked_at(slot_new(0, 0));

    // Pre-booked anchor in the running Tue 12:00 session (40% used -> 60% gap left)
    out[1] = task_new("triage", "Release blocker sweep", "Codex", "openai", 40)
        .with_title_zh("发版阻塞缺陷清扫")
        .with_detail("Verify 8 P0 regressions before freeze")
        .with_detail_zh("代码冻结前核验 8 项 P0 回归")
        .with_booked_at(slot_new(0, 1));

    // Oversized task (140% > 100%) -> splits across Tue 12:00 (60%) + Tue 17:00 (80%)
    out[2] = task_new("oauth", "Migrate auth to OAuth 2.1", "Claude Code", "claude", 140)
        .with_title_zh("鉴权升级至 OAuth 2.1")
        .with_detail("Move every login to PKCE & preserve refresh tokens")
        .with_detail_zh("全量迁移至 PKCE 并兼容存量刷新令牌");

    // Small 20% task -> packs right into remaining 20% gap of Tue 17:00
    out[3] = task_new("changelog", "Draft release notes", "Gemini CLI", "gemini", 20)
        .with_title_zh("生成版本发布说明")
        .with_detail("Group merged PRs since Nov 1 for customers")
        .with_detail_zh("按功能模块归纳合并 PR 说明");

    // Fits Wed 07:00 (55%)
    out[4] = task_new("api-docs", "Public API reference", "Codex", "openai", 55)
        .with_title_zh("补全公开 API 参考手册")
        .with_detail("Every endpoint with curl and Rust SDK examples")
        .with_detail_zh("为每个端点生成 curl 与 SDK 调用示例");

    // Small 40% task -> packs into Wed 07:00 (55% + 40% = 95%)
    out[5] = task_new("flaky", "Fix flaky checkout tests", "Claude Code", "claude", 40)
        .with_title_zh("修复结账偶发失败测试")
        .with_detail("Isolate webhook race in 12 integration specs")
        .with_detail_zh("隔离 12 组集成用例中的回调竞态");

    // Oversized 155% task -> splits across Wed 12:00 (100%) + Wed 17:00 (55%)
    out[6] = task_new("billing", "Extract billing webhooks", "Claude Code", "claude", 155)
        .with_title_zh("拆出计费 Webhook 服务")
        .with_detail("Move invoices, usage meters & retries out of monolith")
        .with_detail_zh("将账单、用量计量与重试从单体应用解耦");

    // Small 45% task -> packs into Wed 17:00 (55% + 45% = 100%)
    out[7] = task_new("tickets", "Cluster support themes", "Gemini CLI", "gemini", 45)
        .with_title_zh("聚类客服工单主题")
        .with_detail("Group 480 tickets with representative quotes")
        .with_detail_zh("对 480 张工单提炼高频反馈原声");

    // Thu 07:00 (65%) leaving Thu 07:00 gap (35%) + Thu 12:00 + Thu 17:00 ready for + Add task
    out[8] = task_new("audit", "Dependency security audit", "Codex", "openai", 65)
        .with_title_zh("依赖项安全合规审计")
        .with_detail("Patch advisory crates & verify lockfile MSRV")
        .with_detail_zh("升级安全公告依赖并校验锁文件兼容性");

    out
}

// --- Main Stateful Component (`ScheduledRuns`, backwards-compatible `type State = ScheduledRuns`) ---

struct ScheduledRuns {
    id: u8[..48] = [],
    title: u8[..96] = [],
    title_zh: u8[..96] = [],
    note: u8[..96] = [],
    note_zh: u8[..96] = [],
    days: ScheduleDay[..14] = [],
    sessions: u8[..16][..12] = [],
    tasks: ScheduledTask[..64] = [],
    now_slot: SessionSlot = SessionSlot { day: 0, session: 1 },
    limit: i64 = 100,
    min_piece: i64 = 15,
    mode: ScheduleMode = ScheduleMode.Auto,
    has_agent_filter: bool = false,
    agent_filter: u8[..48] = [],
    has_held_task: bool = false,
    held_task_id: u8[..48] = [],
    has_inspected_task: bool = false,
    inspected_task_id: u8[..48] = [],
    has_hovered_slot: bool = false,
    hovered_slot: SessionSlot = SessionSlot {},
    pack_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    pack_initialized: bool = false,
    has_toast: bool = false,
    toast_msg: u8[..160] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    next_seq: i64 = 20,
    started_at_secs: f64 = 0.0,
    loading: bool = false,
    empty: bool = false,
    measured_width: f32 = BOARD_MAX_W,
    // Snapshot for smooth `pro_popover_presence` inspector exit animation
    last_insp_valid: bool = false,
    last_insp_icon: u8[..32] = [],
    last_insp_agent: u8[..48] = [],
    last_insp_title: u8[..96] = [],
    last_insp_usage: i64 = 0,
    last_insp_where: u8[..160] = [],
    // Typed event log
    events: ScheduledRunsEvent[..32] = [],
}

type State = ScheduledRuns;

fn emit_event(m: ScheduledRuns&, ev: ScheduledRunsEvent) {
    if m.events.len < MAX_EVENTS {
        let next_n = m.events.len + 1;
        m.events.resize(next_n, ScheduledRunsEvent.Scheduled { part_count: 0 });
        m.events[next_n - 1] = ev;
    }
}

fn clear_events(m: ScheduledRuns&) {
    m.events.resize(0, ScheduledRunsEvent.Scheduled { part_count: 0 });
}

fn event_count(m: const ScheduledRuns&) -> i64 {
    m.events.len
}

fn set_toast(m: ScheduledRuns&, msg: const u8[:]) {
    let now = kui_ui::now_secs();
    m.has_toast = true;
    m.toast_msg = buf160(msg);
    m.toast_timer = kui::ProToastTimer {
        started: now,
        paused: 0.0,
        hover_start: -1.0,
    };
}

// Create a `ScheduledRuns` board preloaded with a 9-task coding backlog across Tue–Thu 5-hour sessions.
fn new(id: const u8[:] = "scheduled-runs") -> ScheduledRuns {
    let rm = kui::disabled_motion();
    let now = kui_ui::now_secs();
    var m = ScheduledRuns {
        id: buf48(if id.len > 0 { id } else { "scheduled-runs" }),
        title: buf96("This week"),
        title_zh: buf96("本周排期"),
        note: buf96("5-hour sessions"),
        note_zh: buf96("5 小时配额窗口"),
        days: default_days(),
        sessions: default_sessions(),
        tasks: default_weekly_tasks(),
        now_slot: slot_new(0, 1),
        limit: 100,
        min_piece: 15,
        mode: ScheduleMode.Auto,
        next_seq: 20,
        started_at_secs: now,
        measured_width: BOARD_MAX_W,
        ..
    };
    m.pack_clock.restart(rm);
    m.pack_initialized = true;
    m
}

// --- Builders (1:1 Rust `ScheduledRuns::with_*`) ---

fn with_title(m: ScheduledRuns, title: const u8[:]) -> ScheduledRuns {
    var out = m;
    out.title = buf96(title);
    out
}

fn with_title_zh(m: ScheduledRuns, title_zh: const u8[:]) -> ScheduledRuns {
    var out = m;
    out.title_zh = buf96(title_zh);
    out
}

fn with_note(m: ScheduledRuns, note: const u8[:]) -> ScheduledRuns {
    var out = m;
    out.note = buf96(note);
    out
}

fn with_note_zh(m: ScheduledRuns, note_zh: const u8[:]) -> ScheduledRuns {
    var out = m;
    out.note_zh = buf96(note_zh);
    out
}

fn with_days(m: ScheduledRuns, days_in: const ScheduleDay[:]) -> ScheduledRuns {
    var out = m;
    let cnt = min(days_in.len, MAX_DAYS);
    out.days.resize(cnt, ScheduleDay {});
    var idx: i64 = 0;
    while idx < cnt {
        out.days[idx] = days_in[idx];
        idx += 1;
    }
    out
}

fn with_sessions(m: ScheduledRuns, sessions_in: const (const u8[:])[:]) -> ScheduledRuns {
    var out = m;
    let cnt = min(sessions_in.len, MAX_SESSIONS);
    out.sessions.resize(cnt, buf16(""));
    var idx: i64 = 0;
    while idx < cnt {
        out.sessions[idx] = buf16(sessions_in[idx]);
        idx += 1;
    }
    out
}

fn with_tasks(m: ScheduledRuns, tasks_in: const ScheduledTask[:]) -> ScheduledRuns {
    var out = m;
    let cnt = min(tasks_in.len, MAX_TASKS);
    out.tasks.resize(cnt, ScheduledTask {});
    var idx: i64 = 0;
    while idx < cnt {
        out.tasks[idx] = tasks_in[idx];
        idx += 1;
    }
    out
}

fn with_now(m: ScheduledRuns, now_slot: SessionSlot) -> ScheduledRuns {
    var out = m;
    out.now_slot = now_slot;
    out
}

fn with_limit(m: ScheduledRuns, limit: i64) -> ScheduledRuns {
    var out = m;
    out.limit = max(10, limit);
    out
}

fn with_min_piece(m: ScheduledRuns, min_piece: i64) -> ScheduledRuns {
    var out = m;
    out.min_piece = max(5, min_piece);
    out
}

fn with_mode(m: ScheduledRuns, mode: ScheduleMode) -> ScheduledRuns {
    var out = m;
    out.mode = mode;
    out
}

fn with_loading(m: ScheduledRuns, loading: bool) -> ScheduledRuns {
    var out = m;
    out.loading = loading;
    out
}

fn with_empty(m: ScheduledRuns, empty: bool) -> ScheduledRuns {
    var out = m;
    out.empty = empty;
    if empty {
        out.tasks.resize(0, ScheduledTask {});
    }
    out
}

// --- Queries & Mutators (1:1 Rust L602-766) ---

fn tasks(m: const ScheduledRuns&) -> const ScheduledTask[:] {
    m.tasks
}

fn mode(m: const ScheduledRuns&) -> ScheduleMode {
    m.mode
}

fn plan(m: const ScheduledRuns&) -> WeekPlan {
    plan_week(
        m.tasks,
        m.days.len,
        m.sessions.len,
        m.now_slot,
        m.limit,
        m.min_piece,
        m.mode,
    )
}

// Switch between `Auto` and `Manual` mode, re-triggering staggered fly-in ONLY when entering `Auto`.
fn set_mode(m: ScheduledRuns&, next_mode: ScheduleMode, rm: bool = false) {
    if m.mode == next_mode { return; }
    m.mode = next_mode;
    m.has_held_task = false;
    m.held_task_id.resize(0);
    m.has_hovered_slot = false;
    if next_mode == ScheduleMode.Auto {
        m.pack_clock.restart(rm);
        m.pack_initialized = true;
    }
    let wp = plan(m);
    emit_event(m, ScheduledRunsEvent.ModeChanged { mode: next_mode });
    emit_event(m, ScheduledRunsEvent.Scheduled { part_count: wp.parts.len });
}

// Re-pack all unbooked tasks into `Auto` mode and replay the staggered fly-in deal.
fn rebalance(m: ScheduledRuns&, zh: bool = false, rm: bool = false) {
    m.mode = ScheduleMode.Auto;
    m.has_held_task = false;
    m.held_task_id.resize(0);
    m.has_hovered_slot = false;
    var idx: i64 = 0;
    while idx < m.tasks.len {
        if idx > 1 && m.tasks[idx].has_booked_at && slot_ge(m.tasks[idx].booked_at, m.now_slot) {
            m.tasks[idx].has_booked_at = false;
        }
        idx += 1;
    }
    m.pack_clock.restart(rm);
    m.pack_initialized = true;
    let wp = plan(m);
    set_toast(m, tr_zh(
        zh,
        "Rebalanced tasks across session quotas",
        "已按会话配额重新均衡排布任务",
    ));
    emit_event(m, ScheduledRunsEvent.Scheduled { part_count: wp.parts.len });
}

// Append `task` and repack the week.
fn add_task(m: ScheduledRuns&, task: ScheduledTask, rm: bool = false) {
    m.empty = false;
    if m.tasks.len < MAX_TASKS {
        let next_n = m.tasks.len + 1;
        m.tasks.resize(next_n, ScheduledTask {});
        m.tasks[next_n - 1] = task;
    }
    if m.mode == ScheduleMode.Auto {
        m.pack_clock.restart(rm);
        m.pack_initialized = true;
    }
    let wp = plan(m);
    emit_event(m, ScheduledRunsEvent.TaskAdded {
        task_id: task.id,
        title: task.title,
        usage: task.usage,
    });
    emit_event(m, ScheduledRunsEvent.Scheduled { part_count: wp.parts.len });
}

fn make_sample_task(seq: i64) -> ScheduledTask {
    var tid: u8[..48] = [];
    format(tid, "task-", seq);
    let pick = seq % 3;
    if pick == 0 {
        return task_new(tid, "Harden webhook signature check", "Claude Code", "claude", 35)
            .with_title_zh("加固 Webhook 签名校验")
            .with_detail("Replay attack window & clock skew tests")
            .with_detail_zh("补充防重放窗口与时钟漂移单测");
    }
    if pick == 1 {
        return task_new(tid, "Generate OpenAPI 3.1 SDK types", "Codex", "openai", 45)
            .with_title_zh("生成 OpenAPI 3.1 SDK 类型")
            .with_detail("Regenerate Rust & TypeScript client bindings")
            .with_detail_zh("重新生成多语言强类型客户端绑定");
    }
    task_new(tid, "Shard analytics events table", "Gemini CLI", "gemini", 125)
        .with_title_zh("拆分分析事件大表分区")
        .with_detail("Online monthly partitioning + backfill migration")
        .with_detail_zh("在线按月分区改造与历史数据回填")
}

// Append a realistic coding task (`35%`–`125%` quota) into the schedule (never resets on 4th+ click!).
fn add_sample_task(m: ScheduledRuns&, zh: bool = false, rm: bool = false) {
    m.next_seq += 1;
    let task = make_sample_task(m.next_seq);
    let shown_title = display_title(task, zh);
    let toast_s = fmt_queued_toast(tr_zh(zh, "Queued", "已加入排期"), shown_title, task.usage);
    set_toast(m, toast_s);
    add_task(m, task, rm);
}

// Manually book or move `task_id` into `slot` (splitting forward if `usage` exceeds remaining capacity).
fn place_task_at(m: ScheduledRuns&, task_id: const u8[:], slot: SessionSlot, rm: bool = false) -> bool {
    if slot_lt(slot, m.now_slot)
        || slot.day < 0 || slot.day >= m.days.len
        || slot.session < 0 || slot.session >= m.sessions.len
    {
        return false;
    }
    var found: i64 = -1;
    var idx: i64 = 0;
    while idx < m.tasks.len {
        if bytes_eq(m.tasks[idx].id, task_id) {
            found = idx;
            break;
        }
        idx += 1;
    }
    if found < 0 { return false; }

    m.tasks[found].has_booked_at = true;
    m.tasks[found].booked_at = slot;
    m.has_held_task = false;
    m.held_task_id.resize(0);
    m.has_hovered_slot = false;
    m.pack_clock.restart(rm);
    m.pack_initialized = true;

    let wp = plan(m);
    emit_event(m, ScheduledRunsEvent.TaskPlaced { task_id: buf48(task_id), slot: slot });
    emit_event(m, ScheduledRunsEvent.Scheduled { part_count: wp.parts.len });
    true
}

// Toggle filtering by an agent runner name (`"Claude Code"`, `"Codex"`, `"Gemini CLI"`).
fn toggle_agent_filter(m: ScheduledRuns&, agent: const u8[:]) {
    if m.has_agent_filter && bytes_eq(m.agent_filter, agent) {
        m.has_agent_filter = false;
        m.agent_filter.resize(0);
    } else {
        m.has_agent_filter = true;
        m.agent_filter = buf48(agent);
    }
    emit_event(m, ScheduledRunsEvent.AgentFiltered {
        has_agent: m.has_agent_filter,
        agent: m.agent_filter,
    });
}

// --- Lookup & Slot Capacity Helpers ---

fn find_task_idx(m: const ScheduledRuns&, tid: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < m.tasks.len {
        if bytes_eq(m.tasks[idx].id, tid) { return idx; }
        idx += 1;
    }
    -1
}

fn collect_crew(m: const ScheduledRuns&) -> CrewEntry[..16] {
    var out: CrewEntry[..16] = [];
    var ti: i64 = 0;
    while ti < m.tasks.len {
        let ag = m.tasks[ti].agent;
        var seen = false;
        var ci: i64 = 0;
        while ci < out.len {
            if bytes_eq(out[ci].agent, ag) {
                seen = true;
                break;
            }
            ci += 1;
        }
        if !seen && out.len < MAX_CREW {
            let next_n = out.len + 1;
            out.resize(next_n, CrewEntry {});
            out[next_n - 1] = CrewEntry { agent: ag, icon: m.tasks[ti].icon };
        }
        ti += 1;
    }
    out
}

fn slot_metrics(wp: const WeekPlan&, slot: SessionSlot) -> i64, i64 {
    var used_sum: i64 = 0;
    var card_cnt: i64 = 0;
    var pi: i64 = 0;
    while pi < wp.parts.len {
        if slot_eq(wp.parts[pi].slot, slot) {
            used_sum += wp.parts[pi].usage;
            card_cnt += 1;
        }
        pi += 1;
    }
    return used_sum, card_cnt;
}

// Exact Rust `can_drop` rule (L1435-1437): future slot, < 2 cards, remaining capacity >= min_piece!
fn can_drop_in_slot(m: const ScheduledRuns&, wp: const WeekPlan&, slot: SessionSlot) -> bool {
    if slot_lt(slot, m.now_slot) { return false; }
    let used_sum, card_cnt = slot_metrics(wp, slot);
    let rem_cap = max(0, max(10, m.limit) - used_sum);
    card_cnt < MAX_CARDS_PER_SESSION && rem_cap >= m.min_piece
}

// --- Visual Primitives (Brand Artwork, Tactile Surface, Icon Button, Rolling Count, Blocked Hatch) ---

fn render_app_artwork(ui: kui_ui::Ui&, icon: const u8[:], side: f32, p: kui::ProPalette) -> kui_ui::El, bool {
    let art = kui::pro_app_artwork(icon);
    if art.len > 0 {
        return kui_ui::svg_el(ui, art, side, 24.0, p.ink), true;
    }
    let bm, has_bm = kui::infer_app_brand(icon);
    if has_bm {
        return kui::brand_mark_el(ui, bm, side, p.ink), true;
    }
    return kui_ui::div(ui), false;
}

// Framed agent provider mark tile matching `agent_mark_tile` in `scheduled_runs.rs` (L768-798).
fn agent_mark_tile(
    ui: kui_ui::Ui&,
    icon: const u8[:],
    agent: const u8[:],
    side: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    let tile_bg = if p.dark { kui_ui::rgb(0x232327) } else { p.card };
    let art_sz = round(side * 0.64);
    let art_el, has_art = render_app_artwork(ui, icon, art_sz, p);
    let content = if has_art {
        art_el
    } else {
        let init = kui::person_initials(agent);
        kui_ui::text_el(ui, if init.len > 0 { init } else { "A" })
            .text_size(9.5)
            .font_semibold()
            .text_color(p.ink)
    };
    kui_ui::div(ui)
        .size(side)
        .flex_none()
        .rounded(5.0)
        .bg(tile_bg)
        .border_1()
        .border_color(p.line_strong)
        .flex_row()
        .items_center()
        .justify_center()
        .child(content)
}

struct TactileCfg {
    eid: u64 = 0,
    radius: f32 = 7.0,
    rest_bg: kgpui::Hsla = kgpui::Hsla { .. },
    hover_bg: kgpui::Hsla = kgpui::Hsla { .. },
    rest_border: kgpui::Hsla = kgpui::Hsla { .. },
    hover_border: kgpui::Hsla = kgpui::Hsla { .. },
    selected: bool = false,
    fill_width: bool = false,
}

// Tactile spring surface matching `pro_tactile` in `pro_chrome.rs` (L2383-2576).
fn srn_tactile(
    ui: kui_ui::Ui&,
    cfg: TactileCfg,
    aria: const u8[:],
    inner: kui_ui::El,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(cfg.eid, "tact-hov"), ui.is_hovered(cfg.eid));
    let down = kui::pro_snappy(ui, eid_key(cfg.eid, "tact-prs"), ui.control_pressed(cfg.eid));
    let sel_t = kui::pro_phase(ui, eid_key(cfg.eid, "tact-sel"), cfg.selected, 0.20, 0.20);

    let bg_t = max(hov, sel_t * 0.65);
    let bdr_t = max(hov, sel_t);
    let face_bg = kui::pro_mix_color(cfg.rest_bg, cfg.hover_bg, bg_t);
    let face_bdr = kui::pro_mix_color(cfg.rest_border, cfg.hover_border, bdr_t);

    let b = ui.bounds_of(cfg.eid);
    let bw = if b.size.width > 1.0 { b.size.width } else { 120.0 };
    let bh = if b.size.height > 1.0 { b.size.height } else { 28.0 };
    let ix: f32 = if rm { 0.0 } else { clamp(bw * 0.012 * down, 0.0, 1.8) };
    let iy: f32 = if rm { 0.0 } else { clamp(bh * 0.024 * down, 0.0, 1.3) };

    var wrap = kui_ui::div(ui)
        .id_u64(cfg.eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .selected(cfg.selected)
        .tab_index(0)
        .relative()
        .rounded(cfg.radius)
        .cursor_pointer()
        .focus_ring(p.focus);

    if cfg.fill_width {
        wrap = wrap.w_full();
    } else {
        wrap = wrap.flex_none();
    }

    if face_bg.a > 0.001 || face_bdr.a > 0.001 {
        var face = kui_ui::div(ui)
            .absolute()
            .left(ix)
            .right(ix)
            .top(iy)
            .bottom(iy)
            .rounded(max(2.0, cfg.radius - iy * 0.35));
        if face_bg.a > 0.001 {
            face = face.bg(face_bg);
        }
        if face_bdr.a > 0.001 {
            face = face.border_1().border_color(face_bdr);
        }
        if !p.dark && hov > 0.02 && down < 0.75 {
            let sh_a = 0.04 * hov * (1.0 - down);
            face = face.shadow(kui_ui::box_shadow(
                kgpui::black().opacity(sh_a),
                kui_ui::point(0.0, 1.5),
                2.0,
                0.0,
            ));
        }
        wrap = wrap.child(face);
    }

    let content_wrap = if !rm && down > 0.01 {
        inner.relative().top(0.5 * down)
    } else {
        inner.relative()
    };
    wrap.child(content_wrap)
}

// Square icon-only tactile button matching `pro_icon_btn` in `pro_chrome.rs` (L905-1071).
fn srn_pro_icon_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    icon: kui::ProIcon,
    side: f32,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "ibtn-hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "ibtn-prs"), ui.control_pressed(eid));
    let face_bg = kui::pro_mix_color(kgpui::transparent_black(), p.hover, hov);
    let fg = kui::pro_mix_color(p.muted, p.ink, hov * 0.75);
    let inset: f32 = if rm { 0.0 } else { 1.3 * down };
    let base_icon_px = clamp(round(side * 0.56), 12.0, 16.0);
    let icon_px = base_icon_px * (1.0 - (if rm { 0.0 } else { 0.10 * down }));

    var btn = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .relative()
        .size(side)
        .flex_none()
        .rounded(7.0)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus);

    if face_bg.a > 0.001 {
        btn = btn.child(
            kui_ui::div(ui)
                .absolute()
                .left(inset)
                .right(inset)
                .top(inset)
                .bottom(inset)
                .rounded(7.0)
                .bg(face_bg),
        );
    }

    btn.child(kui_ui::div(ui).relative().child(kui::pro_icon(ui, icon, icon_px, fg)))
}

// Full-cell responsive `-45deg` diagonal hatch canvas (`step = 8.0`, matching Rust L1470-1507).
fn blocked_hatch_canvas(
    ui: kui_ui::Ui&,
    w_px: f32,
    h_px: f32,
    line_c: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let hw = max(16.0, w_px);
    let hh = max(16.0, h_px);
    var off: f32 = -hh;
    while off <= hw + hh {
        let x0 = max(0.0, off);
        let y0 = max(0.0, x0 - off);
        let x1 = min(hw, off + hh);
        let y1 = min(hh, x1 - off);
        if x1 > x0 + 1.0 && y1 > y0 + 1.0 {
            pb.reset();
            pb.move_to(kui_ui::point(x0, y0));
            pb.line_to(kui_ui::point(x1, y1));
            pb.stroke_into(dl, 1.0, line_c, false);
        }
        off += 8.0;
    }
    kui_ui::div(ui)
        .absolute()
        .inset_0()
        .rounded(10.0)
        .overflow_hidden()
        .child(kui_ui::canvas_el(ui, hw, hh, dl.vertices))
}

// --- Interaction & Keyboard Processing ---

fn handle_interactions(
    m: ScheduledRuns&,
    ui: kui_ui::Ui&,
    base: u64,
    zh: bool,
    rm: bool,
) {
    // 1. Empty state CTA ("Load weekly backlog")
    if (m.empty || m.tasks.len == 0) && ui.was_clicked(load_week_eid(base)) {
        m.empty = false;
        m.tasks = default_weekly_tasks();
        m.pack_clock.restart(rm);
        m.pack_initialized = true;
        return;
    }
    if m.empty || m.tasks.len == 0 {
        return;
    }

    // 2. Keyboard interactions (Escape clears held/inspected/filter; Left/Right switches Auto/Manual tab)
    let auto_id = mode_auto_eid(base);
    let manual_id = mode_manual_eid(base);
    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kn = ui.event_key_name(ev);
            if key_is_escape(kn) {
                if m.has_held_task || m.has_inspected_task {
                    m.has_held_task = false;
                    m.held_task_id.resize(0);
                    m.has_inspected_task = false;
                    m.inspected_task_id.resize(0);
                    m.has_hovered_slot = false;
                } else if m.has_agent_filter {
                    m.has_agent_filter = false;
                    m.agent_filter.resize(0);
                    emit_event(m, ScheduledRunsEvent.AgentFiltered {
                        has_agent: false,
                        agent: [],
                    });
                }
            } else if ui.is_focused(auto_id) || ui.is_focused(manual_id) {
                if key_is_left(kn) && m.mode == ScheduleMode.Manual {
                    set_mode(m, ScheduleMode.Auto, rm);
                } else if key_is_right(kn) && m.mode == ScheduleMode.Auto {
                    set_mode(m, ScheduleMode.Manual, rm);
                }
            }
        }
        ev_i += 1;
    }

    // 3. Header button clicks
    if ui.was_clicked(auto_id) {
        set_mode(m, ScheduleMode.Auto, rm);
    }
    if ui.was_clicked(manual_id) {
        set_mode(m, ScheduleMode.Manual, rm);
    }
    if ui.was_clicked(add_task_eid(base)) {
        add_sample_task(m, zh, rm);
    }
    if ui.was_clicked(rebalance_eid(base)) {
        rebalance(m, zh, rm);
    }
    if ui.was_clicked(close_insp_eid(base)) {
        m.has_inspected_task = false;
        m.inspected_task_id.resize(0);
        m.has_held_task = false;
        m.held_task_id.resize(0);
        m.has_hovered_slot = false;
    }

    // 4. Agent crew filter clicks
    let crew = collect_crew(m);
    var ci: i64 = 0;
    while ci < crew.len {
        if ui.was_clicked(crew_eid(base, crew[ci].agent)) {
            toggle_agent_filter(m, crew[ci].agent);
            break;
        }
        ci += 1;
    }

    // 5. Card clicks (stack + grid) and droppable cell clicks
    let pre_plan = plan(m);
    var clicked_card = false;

    // 5a. Stack cards (Rust L1291-1299)
    var ui_idx: i64 = 0;
    while ui_idx < pre_plan.unscheduled_ids.len {
        let uid = pre_plan.unscheduled_ids[ui_idx];
        if ui.was_clicked(stack_card_eid(base, uid)) {
            clicked_card = true;
            if m.has_held_task && bytes_eq(m.held_task_id, uid) {
                m.has_held_task = false;
                m.held_task_id.resize(0);
                m.has_hovered_slot = false;
            } else {
                m.has_held_task = true;
                m.held_task_id = uid;
            }
            m.has_inspected_task = true;
            m.inspected_task_id = uid;
            break;
        }
        ui_idx += 1;
    }

    // 5b. Grid part chips (Rust L1635-1652, stop_propagation equivalent via `clicked_card`)
    if !clicked_card {
        var pi: i64 = 0;
        while pi < pre_plan.parts.len {
            let pt = pre_plan.parts[pi];
            let peid = chip_eid(base, pt.task_id, pt.slot.day, pt.slot.session, pt.part);
            if ui.was_clicked(peid) {
                clicked_card = true;
                let movable = !slot_lt(pt.slot, m.now_slot);
                if m.has_inspected_task && bytes_eq(m.inspected_task_id, pt.task_id) {
                    m.has_inspected_task = false;
                    m.inspected_task_id.resize(0);
                } else {
                    m.has_inspected_task = true;
                    m.inspected_task_id = pt.task_id;
                }
                if movable {
                    if m.has_held_task && bytes_eq(m.held_task_id, pt.task_id) {
                        m.has_held_task = false;
                        m.held_task_id.resize(0);
                        m.has_hovered_slot = false;
                    } else {
                        m.has_held_task = true;
                        m.held_task_id = pt.task_id;
                    }
                }
                break;
            }
            pi += 1;
        }
    }

    // 5c. Cell drop clicks (CRITICAL BUG #1 & #2 FIX: MUST verify `can_drop_in_slot`!)
    if !clicked_card && m.has_held_task {
        var placed = false;
        var s_i: i64 = 0;
        while s_i < m.sessions.len && !placed {
            var d_i: i64 = 0;
            while d_i < m.days.len && !placed {
                let slot = slot_new(d_i, s_i);
                if can_drop_in_slot(m, pre_plan, slot) && ui.was_clicked(cell_eid(base, d_i, s_i)) {
                    let hid = m.held_task_id;
                    m.has_hovered_slot = false;
                    place_task_at(m, hid, slot, rm);
                    placed = true;
                }
                d_i += 1;
            }
            s_i += 1;
        }
    }
}

fn sync_hovered_slot(m: ScheduledRuns&, ui: const kui_ui::Ui&, base: u64, wp: const WeekPlan&) {
    if !m.has_held_task {
        m.has_hovered_slot = false;
        return;
    }
    var found = false;
    var s_i: i64 = 0;
    while s_i < m.sessions.len && !found {
        var d_i: i64 = 0;
        while d_i < m.days.len && !found {
            let slot = slot_new(d_i, s_i);
            if can_drop_in_slot(m, wp, slot) && ui.is_hovered(cell_eid(base, d_i, s_i)) {
                m.has_hovered_slot = true;
                m.hovered_slot = slot;
                found = true;
            }
            d_i += 1;
        }
        s_i += 1;
    }
    if !found {
        m.has_hovered_slot = false;
    }
}

// --- View Sub-Builders ---

fn build_top_bar(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    m: const ScheduledRuns&,
    card_bg: kgpui::Hsla,
    zh: bool,
    rm: bool,
) -> kui_ui::El {
    // Distinct agent crew filter chips (Rust L878-946)
    let crew = collect_crew(m);
    var crew_row = kui_ui::div(ui)
        .id_u64(crew_group_eid(base))
        .role(kgpui::Role.Group)
        .aria_label(tr_zh(zh, "Filter tasks by agent", "按智能体筛选任务"))
        .flex_row()
        .items_center()
        .gap(4.0);

    var ci: i64 = 0;
    while ci < crew.len {
        let ag_name = crew[ci].agent;
        let ag_icon = crew[ci].icon;
        let is_on = m.has_agent_filter && bytes_eq(m.agent_filter, ag_name);
        let dimmed = m.has_agent_filter && !is_on;
        let dim_t = kui::pro_spring_f32(
            ui,
            crew_dim_eid(base, ag_name),
            if dimmed { 0.52 } else { 1.0 },
            0.22,
        );

        let art_el, has_art = render_app_artwork(ui, ag_icon, 13.5, p);
        let lead_el = if has_art {
            art_el
        } else {
            kui_ui::text_el(ui, "A").text_size(10.0).text_color(p.ink)
        };

        var chip_inner = kui_ui::div(ui)
            .h(26.0)
            .px_pad(6.0)
            .flex_row()
            .items_center()
            .gap(5.0)
            .child(lead_el);
        if is_on {
            chip_inner = chip_inner.child(
                kui_ui::text_el(ui, ag_name)
                    .text_size(11.5)
                    .font_medium()
                    .text_color(p.ink)
                    .whitespace_nowrap(),
            );
        }

        let cfg = TactileCfg {
            eid: crew_eid(base, ag_name),
            radius: 7.0,
            rest_bg: if is_on { p.accent_soft } else { card_bg },
            hover_bg: p.chip_hover,
            rest_border: if is_on { p.blue } else { p.line_strong },
            hover_border: p.blue,
            selected: is_on,
            fill_width: false,
        };
        crew_row = crew_row.child(
            kui_ui::div(ui)
                .flex_none()
                .opacity(dim_t)
                .child(srn_tactile(ui, cfg, ag_name, chip_inner, p, rm)),
        );
        ci += 1;
    }

    // Auto / Manual liquid segmented switch (Rust L948-1026)
    let is_auto = m.mode == ScheduleMode.Auto;
    let m_surf = modes_eid(base);
    let m_auto = mode_auto_eid(base);
    let m_manual = mode_manual_eid(base);
    let sel_tab_eid = if is_auto { m_auto } else { m_manual };
    let pill_ready = ui.bounds_of(m_surf).size.width >= 1.0 && ui.bounds_of(sel_tab_eid).size.height >= 1.0;

    let mode_switch = kui_ui::div(ui)
        .id_u64(m_surf)
        .role(kgpui::Role.TabList)
        .aria_label(tr_zh(zh, "Scheduling mode", "排期模式"))
        .relative()
        .p(2.0)
        .flex_none()
        .rounded(8.0)
        .bg(p.chip)
        .flex_row()
        .items_center()
        .gap(2.0)
        .child(kui::pro_pill_indicator(ui, m_surf, sel_tab_eid, 6.0, card_bg, p.line, !p.dark))
        .child(
            kui_ui::div(ui)
                .id_u64(m_auto)
                .role(kgpui::Role.Tab)
                .aria_label(tr_zh(zh, "Auto pack sessions", "自动装箱排期"))
                .selected(is_auto)
                .tab_index(0)
                .relative()
                .h(24.0)
                .px_pad(9.0)
                .rounded(6.0)
                .when(!pill_ready && is_auto) {
                    it.bg(card_bg).border_1().border_color(p.line).when(!p.dark) { it.shadow_sm() }
                }
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(kui::pro_icon(ui, kui::ProIcon.Sparkles, 11.5, if is_auto { p.blue } else { p.muted }))
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Auto", "自动"))
                        .text_size(12.0)
                        .font_medium()
                        .text_color(if is_auto { p.strong } else { p.text })
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(m_manual)
                .role(kgpui::Role.Tab)
                .aria_label(tr_zh(zh, "Manual session placement", "手动放入窗口"))
                .selected(!is_auto)
                .tab_index(0)
                .relative()
                .h(24.0)
                .px_pad(9.0)
                .rounded(6.0)
                .when(!pill_ready && !is_auto) {
                    it.bg(card_bg).border_1().border_color(p.line).when(!p.dark) { it.shadow_sm() }
                }
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Manual", "手动"))
                        .text_size(12.0)
                        .font_medium()
                        .text_color(if !is_auto { p.strong } else { p.text })
                        .whitespace_nowrap(),
                ),
        );

    // + Add task & Rebalance tactile buttons (Rust L1062-1117)
    let add_btn = srn_tactile(
        ui,
        TactileCfg {
            eid: add_task_eid(base),
            radius: 7.0,
            rest_bg: card_bg,
            hover_bg: p.chip_hover,
            rest_border: p.line_strong,
            hover_border: p.line_strong,
            selected: false,
            fill_width: false,
        },
        tr_zh(zh, "Add task to week", "新增待排任务"),
        kui_ui::div(ui)
            .h(26.0)
            .px_pad(8.0)
            .flex_row()
            .items_center()
            .gap(4.0)
            .child(kui::pro_icon(ui, kui::ProIcon.Plus, 11.5, p.muted))
            .child(
                kui_ui::text_el(ui, tr_zh(zh, "Add task", "新增任务"))
                    .text_size(11.5)
                    .font_medium()
                    .text_color(p.ink)
                    .whitespace_nowrap(),
            ),
        p,
        rm,
    );

    let rebal_btn = srn_tactile(
        ui,
        TactileCfg {
            eid: rebalance_eid(base),
            radius: 7.0,
            rest_bg: card_bg,
            hover_bg: p.chip_hover,
            rest_border: p.line_strong,
            hover_border: p.line_strong,
            selected: false,
            fill_width: false,
        },
        tr_zh(zh, "Rebalance weekly slots", "重新均衡排期"),
        kui_ui::div(ui)
            .h(26.0)
            .px_pad(8.0)
            .flex_row()
            .items_center()
            .gap(4.0)
            .child(kui::pro_icon(ui, kui::ProIcon.Refresh, 11.5, p.muted))
            .child(
                kui_ui::text_el(ui, tr_zh(zh, "Rebalance", "重排均衡"))
                    .text_size(11.5)
                    .font_medium()
                    .text_color(p.text)
                    .whitespace_nowrap(),
            ),
        p,
        rm,
    );

    // Rolling task count readout (`pro_rolling_value`, Rust L1118-1127)
    let shown_cnt, roll_dy = kui::pro_rolling_value(ui, tasks_cnt_eid(base), m.tasks.len);
    let cnt_i: i64 = round(shown_cnt) as i64;
    let cnt_lbl = fmt_tasks_cnt_u8(cnt_i, tr_zh(zh, " tasks", " 项任务"));
    let cnt_el = kui_ui::text_el(ui, cnt_lbl)
        .relative()
        .top(if rm { 0.0 } else { roll_dy })
        .text_size(12.0)
        .text_color(p.muted)
        .whitespace_nowrap();

    let title_grp = items_baseline(
        kui_ui::div(ui)
            .flex_row()
            .gap(8.0)
            .child(
                kui_ui::text_el(ui, tr_zh(zh, m.title, m.title_zh))
                    .text_size(15.0)
                    .font_medium()
                    .text_color(p.strong)
                    .whitespace_nowrap(),
            )
            .child(
                kui_ui::text_el(ui, tr_zh(zh, m.note, m.note_zh))
                    .text_size(12.0)
                    .text_color(p.muted)
                    .whitespace_nowrap(),
            ),
    );

    kui_ui::div(ui)
        .w_full()
        .mb(12.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(10.0)
        .child(title_grp)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(8.0)
                .child(crew_row)
                .child(add_btn)
                .child(rebal_btn)
                .child(cnt_el)
                .child(mode_switch),
        )
}

fn build_left_stack(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    m: const ScheduledRuns&,
    wp: const WeekPlan&,
    card_bg: kgpui::Hsla,
    lane_bg: kgpui::Hsla,
    zh: bool,
    rm: bool,
) -> kui_ui::El {
    let stack_total_h: f32 = 30.0 + m.sessions.len * (CELL_H + 4.0);

    var stack_cards = kui_ui::div(ui)
        .id_u64(stack_scroll_eid(base))
        .w_full()
        .flex_1()
        .min_h_0()
        .overflow_y_scroll()
        .px_pad(2.0)
        .pb(4.0)
        .flex_col()
        .gap(4.0);

    if wp.unscheduled_ids.len == 0 {
        let center_h = max(220.0, stack_total_h - 46.0);
        stack_cards = stack_cards.child(
            kui_ui::div(ui)
                .w_full()
                .flex_1()
                .min_h(center_h)
                .px_pad(10.0)
                .flex_col()
                .items_center()
                .justify_center()
                .gap(6.0)
                .child(kui::pro_check_draw(ui, all_sched_chk_eid(base), true, 18.0, false, p.green))
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Everything's scheduled", "全部任务已排入会话"))
                        .text_size(12.0)
                        .text_color(p.muted)
                        .text_center(),
                )
                .child(
                    kui_ui::text_el(
                        ui,
                        tr_zh(
                            zh,
                            "Switch to Manual or click + Add task to test packing",
                            "切换至“手动”或点击“新增任务”测试配额装箱",
                        ),
                    )
                    .text_size(11.0)
                    .text_color(p.faint)
                    .text_center(),
                ),
        );
    } else {
        var ui_idx: i64 = 0;
        while ui_idx < wp.unscheduled_ids.len {
            let uid = wp.unscheduled_ids[ui_idx];
            let tidx = find_task_idx(m, uid);
            if tidx >= 0 {
                let task = m.tasks[tidx];
                let no_room = id_in_list(wp.no_room_ids, uid);
                let is_held = m.has_held_task && bytes_eq(m.held_task_id, uid);
                let dimmed = m.has_agent_filter && !bytes_eq(m.agent_filter, task.agent);

                let det_s, _ = display_detail(task, zh);
                let default_sub = fmt_agent_detail(task.agent, det_s);
                let sub_txt: const u8[:] = if no_room {
                    tr_zh(zh, "No room left in this week's sessions", "本周剩余会话配额不足")
                } else if is_held {
                    tr_zh(zh, "Click any highlighted session cell to place →", "请点击右侧高亮会话格放入 →")
                } else {
                    default_sub
                };
                let title_s = display_title(task, zh);
                let aria_s = fmt_title_pct_aria(title_s, task.usage);
                let pct_s = fmt_pct_u8(task.usage);
                let over_limit = task.usage > m.limit;

                let card_inner = kui_ui::div(ui)
                    .w_full()
                    .h(CARD_H)
                    .px_pad(8.0)
                    .py_pad(6.0)
                    .flex_col()
                    .justify_between()
                    .child(
                        kui_ui::div(ui)
                            .w_full()
                            .flex_row()
                            .items_center()
                            .gap(6.0)
                            .child(agent_mark_tile(ui, task.icon, task.agent, 18.0, p))
                            .child(
                                kui_ui::div(ui)
                                    .flex_1()
                                    .min_w_0()
                                    .child(
                                        kui_ui::text_el(ui, title_s)
                                            .w_full()
                                            .text_size(11.5)
                                            .font_medium()
                                            .text_color(p.ink)
                                            .whitespace_nowrap()
                                            .truncate(),
                                    ),
                            )
                            .child(
                                kui_ui::div(ui)
                                    .flex_none()
                                    .px_pad(5.0)
                                    .h(15.0)
                                    .rounded(4.0)
                                    .bg(if over_limit { p.accent_soft } else { p.chip })
                                    .flex_row()
                                    .items_center()
                                    .child(
                                        kui_ui::text_el(ui, pct_s)
                                            .text_size(10.0)
                                            .font_medium()
                                            .text_color(if over_limit { p.blue } else { p.text })
                                            .whitespace_nowrap(),
                                    ),
                            ),
                    )
                    .child(
                        kui_ui::div(ui)
                            .w_full()
                            .pl(24.0)
                            .min_w_0()
                            .child(
                                kui_ui::text_el(ui, sub_txt)
                                    .w_full()
                                    .text_size(10.5)
                                    .text_color(if no_room {
                                        p.amber_ink
                                    } else if is_held {
                                        p.blue
                                    } else {
                                        p.muted
                                    })
                                    .whitespace_nowrap()
                                    .truncate(),
                            ),
                    );

                let card_cfg = TactileCfg {
                    eid: stack_card_eid(base, task.id),
                    radius: 7.0,
                    rest_bg: card_bg,
                    hover_bg: p.chip_hover,
                    rest_border: if is_held {
                        p.blue
                    } else if no_room {
                        p.amber.opacity(0.55)
                    } else {
                        p.line_strong
                    },
                    hover_border: p.blue,
                    selected: is_held,
                    fill_width: true,
                };

                stack_cards = stack_cards.child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_none()
                        .rounded(7.0)
                        .shadow(srn_card_shadow(p.dark))
                        .opacity(if dimmed { 0.35 } else { 1.0 })
                        .child(srn_tactile(ui, card_cfg, aria_s, card_inner, p, rm)),
                );
            }
            ui_idx += 1;
        }
    }

    let cnt_badge = fmt_count_u8(wp.unscheduled_ids.len);
    kui_ui::div(ui)
        .id_u64(left_stack_eid(base))
        .w(STACK_W)
        .flex_none()
        .h(stack_total_h)
        .p(4.0)
        .rounded(14.0)
        .bg(lane_bg)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full()
                .h(30.0)
                .px_pad(8.0)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_between()
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "To schedule", "待排入队列"))
                        .text_size(11.5)
                        .font_medium()
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::div(ui)
                        .min_w(20.0)
                        .h(18.0)
                        .px_pad(5.0)
                        .rounded(6.0)
                        .bg(p.chip)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(
                            kui_ui::text_el(ui, cnt_badge)
                                .text_size(11.0)
                                .font_medium()
                                .text_color(p.text)
                                .whitespace_nowrap(),
                        ),
                ),
        )
        .child(stack_cards)
}

fn build_week_grid(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    m: const ScheduledRuns&,
    wp: const WeekPlan&,
    card_bg: kgpui::Hsla,
    well_bg: kgpui::Hsla,
    pack_age: f32,
    zh: bool,
    rm: bool,
) -> kui_ui::El {
    // Day column header pills (Rust L1350-1390)
    var head_row = kui_ui::div(ui)
        .w_full()
        .h(30.0)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(4.0)
        .child(kui_ui::div(ui).w(34.0).flex_none());

    var d_i: i64 = 0;
    while d_i < m.days.len {
        let day = m.days[d_i];
        let day_upper = to_ascii_upper_buf32(display_name(day, zh));
        var lbl_pair = items_baseline(
            kui_ui::div(ui)
                .flex_row()
                .gap(5.0)
                .child(
                    kui_ui::text_el(ui, day_upper)
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        );
        if day.has_date {
            lbl_pair = lbl_pair.child(
                kui_ui::text_el(ui, day.date)
                    .text_size(12.0)
                    .font_medium()
                    .text_color(p.text)
                    .whitespace_nowrap(),
            );
        }
        head_row = head_row.child(
            kui_ui::div(ui)
                .id_u64(day_hdr_eid(base, d_i))
                .flex_1()
                .min_w(136.0)
                .h(26.0)
                .px_pad(8.0)
                .rounded(8.0)
                .bg(well_bg)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .child(lbl_pair),
        );
        d_i += 1;
    }

    var week_col = kui_ui::div(ui)
        .id_u64(week_col_eid(base))
        .flex_1()
        .min_w_0()
        .flex_col()
        .gap(4.0)
        .child(head_row);

    let meter_fill_default = if p.dark { kui_ui::rgb(0x55555c) } else { kui_ui::rgb(0xc0c0c8) };
    let hatch_c = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.05) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.045) };

    var s_i: i64 = 0;
    while s_i < m.sessions.len {
        var s_row = kui_ui::div(ui)
            .w_full()
            .h(CELL_H)
            .flex_none()
            .flex_row()
            .items_stretch()
            .gap(4.0)
            .child(
                kui_ui::div(ui)
                    .w(34.0)
                    .flex_none()
                    .pt(6.0)
                    .child(
                        kui_ui::text_el(ui, m.sessions[s_i])
                            .text_size(11.0)
                            .text_color(p.faint)
                            .whitespace_nowrap(),
                    ),
            );

        d_i = 0;
        while d_i < m.days.len {
            let slot = slot_new(d_i, s_i);
            let is_past = slot_lt(slot, m.now_slot);
            let is_now = slot_eq(slot, m.now_slot);
            let used_sum, card_cnt = slot_metrics(wp, slot);
            let rem_cap = max(0, max(10, m.limit) - used_sum);
            let can_drop = !is_past && card_cnt < MAX_CARDS_PER_SESSION && rem_cap >= m.min_piece;
            let holding_any = m.has_held_task;
            let is_hov_slot = m.has_hovered_slot && slot_eq(m.hovered_slot, slot);

            let glow_target: f32 = if holding_any && can_drop {
                if is_hov_slot { 1.0 } else { 0.45 }
            } else {
                0.0
            };
            let drop_glow = kui::pro_spring_f32(ui, dglow_eid(base, d_i, s_i), glow_target, 0.22);

            let cell_bg = if is_past {
                kgpui::transparent_black()
            } else if drop_glow > 0.01 {
                kui::pro_mix_color(well_bg, p.blue.opacity(if p.dark { 0.18 } else { 0.12 }), drop_glow)
            } else {
                well_bg
            };
            let cell_bdr = if drop_glow > 0.01 {
                kui::pro_mix_color(p.line, p.blue.opacity(0.75), drop_glow)
            } else {
                p.line
            };

            var chips_col = kui_ui::div(ui)
                .relative()
                .w_full()
                .flex_1()
                .flex_col()
                .gap(4.0);

            var pi: i64 = 0;
            while pi < wp.parts.len {
                let pt = wp.parts[pi];
                if !slot_eq(pt.slot, slot) {
                    pi += 1;
                    continue;
                }
                let tidx = find_task_idx(m, pt.task_id);
                if tidx >= 0 {
                    let task = m.tasks[tidx];
                    let dimmed = is_past || (m.has_agent_filter && !bytes_eq(m.agent_filter, task.agent));
                    let is_insp = m.has_inspected_task && bytes_eq(m.inspected_task_id, task.id);
                    let is_held = m.has_held_task && bytes_eq(m.held_task_id, task.id);

                    // Staggered fly-in from left stack (Rust L1524-1531: skips past cells, capped at 0.45s)
                    let fly_t: f32 = if rm || is_past {
                        1.0
                    } else {
                        let delay = min((pi as f32) * 0.055, 0.45);
                        kui::pro_ease(kui_ui::clamp01((pack_age - delay) / 0.34))
                    };
                    let dx: f32 = if rm { 0.0 } else { -16.0 * (1.0 - fly_t) };
                    let dy: f32 = if rm { 0.0 } else { -5.0 * (1.0 - fly_t) };
                    let chip_op: f32 = (if dimmed { 0.44 } else { 1.0 }) * (0.2 + 0.8 * fly_t);

                    let title_s = display_title(task, zh);
                    let det_s, has_det = display_detail(task, zh);
                    let sub_s: const u8[:] = if has_det { det_s } else { task.agent };
                    let aria_s = fmt_title_pct_aria(title_s, pt.usage);
                    let pct_s = fmt_pct_u8(pt.usage);

                    var row1 = kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .gap(5.0)
                        .child(agent_mark_tile(ui, task.icon, task.agent, 17.0, p))
                        .child(
                            kui_ui::div(ui)
                                .flex_1()
                                .min_w_0()
                                .child(
                                    kui_ui::text_el(ui, title_s)
                                        .w_full()
                                        .text_size(11.5)
                                        .font_medium()
                                        .text_color(p.ink)
                                        .whitespace_nowrap()
                                        .truncate(),
                                ),
                        );
                    if pt.parts > 1 {
                        let part_s = fmt_part_u8(pt.part, pt.parts);
                        row1 = row1.child(
                            kui_ui::text_el(ui, part_s)
                                .flex_none()
                                .text_size(10.0)
                                .font_medium()
                                .text_color(p.blue)
                                .whitespace_nowrap(),
                        );
                    }

                    let row2 = kui_ui::div(ui)
                        .w_full()
                        .pl(22.0)
                        .flex_row()
                        .items_center()
                        .justify_between()
                        .gap(4.0)
                        .child(
                            kui_ui::div(ui)
                                .flex_1()
                                .min_w_0()
                                .child(
                                    kui_ui::text_el(ui, sub_s)
                                        .w_full()
                                        .text_size(10.5)
                                        .text_color(p.muted)
                                        .whitespace_nowrap()
                                        .truncate(),
                                ),
                        )
                        .child(
                            kui_ui::div(ui)
                                .flex_none()
                                .px_pad(4.5)
                                .h(15.0)
                                .rounded(4.0)
                                .bg(p.chip)
                                .flex_row()
                                .items_center()
                                .child(
                                    kui_ui::text_el(ui, pct_s)
                                        .text_size(10.0)
                                        .text_color(p.text)
                                        .whitespace_nowrap(),
                                ),
                        );

                    let chip_inner = kui_ui::div(ui)
                        .w_full()
                        .h(CARD_H)
                        .px_pad(7.0)
                        .py_pad(6.0)
                        .flex_col()
                        .justify_between()
                        .child(row1)
                        .child(row2);

                    let chip_cfg = TactileCfg {
                        eid: chip_eid(base, pt.task_id, d_i, s_i, pt.part),
                        radius: 7.0,
                        rest_bg: card_bg,
                        hover_bg: p.chip_hover,
                        rest_border: if is_held || is_insp { p.blue } else { p.line_strong },
                        hover_border: p.blue,
                        selected: is_held || is_insp,
                        fill_width: true,
                    };

                    chips_col = chips_col.child(
                        kui_ui::div(ui)
                            .relative()
                            .left(dx)
                            .top(dy)
                            .w_full()
                            .flex_none()
                            .rounded(7.0)
                            .when(!p.dark && !is_past) { it.shadow_sm() }
                            .opacity(chip_op)
                            .child(srn_tactile(ui, chip_cfg, aria_s, chip_inner, p, rm)),
                    );
                }
                pi += 1;
            }

            let ratio = kui_ui::clamp01((used_sum as f32) / max(1, m.limit));
            let meter_fill = if ratio >= 0.92 {
                p.amber
            } else if is_now {
                p.blue
            } else {
                meter_fill_default
            };

            let cid = cell_eid(base, d_i, s_i);
            var cell = kui_ui::div(ui)
                .id_u64(cid)
                .relative()
                .flex_1()
                .min_w(136.0)
                .h(CELL_H)
                .p(4.0)
                .pb(18.0)
                .rounded(10.0)
                .bg(cell_bg)
                .border_1()
                .border_color(cell_bdr)
                .flex_col();

            if holding_any && can_drop {
                let drop_aria = fmt_cell_drop_aria(display_name(m.days[d_i], zh), m.sessions[s_i], zh);
                cell = cell
                    .role(kgpui::Role.Button)
                    .aria_label(drop_aria)
                    .tab_index(0)
                    .cursor_pointer()
                    .focus_ring(p.focus);
            }

            if holding_any && !can_drop {
                let cb = ui.bounds_of(cid);
                let hw = if cb.size.width > 1.0 { cb.size.width } else { 184.0 };
                let hh = if cb.size.height > 1.0 { cb.size.height } else { CELL_H };
                cell = cell.child(blocked_hatch_canvas(ui, hw, hh, hatch_c));
            }

            if is_now {
                cell = cell.child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(0.0)
                        .right(0.0)
                        .top(-2.0)
                        .h(2.0)
                        .bg(p.red)
                        .child(
                            kui_ui::div(ui)
                                .absolute()
                                .left(-3.5)
                                .top(-3.0)
                                .size(8.0)
                                .rounded_full()
                                .bg(p.red),
                        ),
                );
            }

            cell = cell
                .child(chips_col)
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(8.0)
                        .right(8.0)
                        .bottom(7.0)
                        .opacity(if is_past { 0.45 } else { 1.0 })
                        .child(kui::pro_spring_bar_keyed(
                            ui,
                            sbar_eid(base, d_i, s_i),
                            ratio,
                            meter_fill,
                            p.chip,
                            4.0,
                            2.0,
                        )),
                );

            s_row = s_row.child(cell);
            d_i += 1;
        }
        week_col = week_col.child(s_row);
        s_i += 1;
    }

    week_col
}

fn format_where_str(
    m: const ScheduledRuns&,
    wp: const WeekPlan&,
    tid: const u8[:],
    zh: bool,
) -> u8[..160] {
    var out: u8[..160] = [];
    var count: i64 = 0;
    var pi: i64 = 0;
    while pi < wp.parts.len {
        let pt = wp.parts[pi];
        if bytes_eq(pt.task_id, tid) {
            if count > 0 && out.len + 3 < 160 {
                out.append(" + ");
            }
            let d_lbl: const u8[:] = if pt.slot.day >= 0 && pt.slot.day < m.days.len {
                display_name(m.days[pt.slot.day], zh)
            } else {
                "Day"
            };
            let s_lbl: const u8[:] = if pt.slot.session >= 0 && pt.slot.session < m.sessions.len {
                m.sessions[pt.slot.session]
            } else {
                "00:00"
            };
            var piece: u8[..64] = [];
            let dn = utf8_clip(d_lbl, 20);
            if dn > 0 { piece.append(d_lbl[0..dn]); }
            piece.push(' ');
            let sn = utf8_clip(s_lbl, 16);
            if sn > 0 { piece.append(s_lbl[0..sn]); }
            format(piece, " (", pt.usage, "%)");
            let rem = 160 - out.len;
            let pn = utf8_clip(piece, rem);
            if pn > 0 { out.append(piece[0..pn]); }
            count += 1;
        }
        pi += 1;
    }
    if count == 0 {
        return buf160(tr_zh(zh, "Waiting in stack", "位于待排栈"));
    }
    out
}

fn build_inspector_bar(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    m: ScheduledRuns&,
    wp: const WeekPlan&,
    card_bg: kgpui::Hsla,
    zh: bool,
    rm: bool,
) -> kui_ui::El, bool {
    var has_insp = false;
    if m.has_inspected_task {
        let tidx = find_task_idx(m, m.inspected_task_id);
        if tidx >= 0 {
            let task = m.tasks[tidx];
            has_insp = true;
            m.last_insp_valid = true;
            m.last_insp_icon = task.icon;
            m.last_insp_agent = task.agent;
            m.last_insp_title = buf96(display_title(task, zh));
            m.last_insp_usage = task.usage;
            m.last_insp_where = format_where_str(m, wp, task.id, zh);
        }
    }

    // Bidirectional `pro_popover_presence` (open 0.20s, close 0.15s, 5px vertical settle)
    let pres_amt = kui::pro_phase(ui, insp_pop_eid(base), has_insp, 0.20, 0.15);
    if (!has_insp && pres_amt <= 0.003) || !m.last_insp_valid {
        return kui_ui::div(ui), false;
    }

    let meta_s = fmt_insp_meta(m.last_insp_agent, m.last_insp_icon, m.last_insp_usage, m.last_insp_where);
    let hint_s = tr_zh(
        zh,
        "Click any highlighted session to move this task",
        "点击任意高亮会话格即可迁移此任务",
    );
    let close_btn = srn_pro_icon_btn(
        ui,
        close_insp_eid(base),
        tr_zh(zh, "Close task details", "关闭详情"),
        kui::ProIcon.Close,
        22.0,
        p,
        rm,
    );

    let dy: f32 = if rm { 0.0 } else { 5.0 * (1.0 - pres_amt) };
    let bar = kui_ui::div(ui)
        .id_u64(insp_bar_eid(base))
        .w_full()
        .mt(10.0)
        .px_pad(12.0)
        .py_pad(8.0)
        .rounded(9.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line_strong)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(10.0)
                .child(
                    kui_ui::text_el(ui, m.last_insp_title)
                        .text_size(12.0)
                        .font_medium()
                        .text_color(p.strong),
                )
                .child(
                    kui_ui::text_el(ui, meta_s)
                        .text_size(12.0)
                        .text_color(p.muted),
                ),
        )
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(10.0)
                .child(
                    kui_ui::text_el(ui, hint_s)
                        .text_size(11.5)
                        .text_color(p.blue),
                )
                .child(close_btn),
        );

    let wrapped = kui_ui::div(ui)
        .relative()
        .top(dy)
        .w_full()
        .opacity(pres_amt)
        .child(bar);
    return wrapped, true;
}

// --- Main Render Entry Points ---

fn render(m: ScheduledRuns&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = is_zh(ui);
    let now = kui_ui::now_secs();
    if m.started_at_secs <= 0.0 {
        m.started_at_secs = now;
    }
    if !m.pack_initialized {
        m.pack_clock.restart(rm);
        m.pack_initialized = true;
    }

    let base = root_eid(m.id);
    let measured = ui.bounds_of(base).size.width;
    let avail_w = if measured > 1.0 {
        measured
    } else if ui.viewport_w > 1.0 {
        ui.viewport_w
    } else {
        BOARD_MAX_W
    };
    if abs(avail_w - m.measured_width) > 1.0 {
        m.measured_width = avail_w;
    }

    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { p.card };
    let lane_bg = if p.dark { kui_ui::rgb(0x161618) } else { kui_ui::rgb(0xf4f4f5) };
    let well_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.03) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.024) };

    // 1. Loading skeleton state (1:1 Rust L817-839)
    if m.loading {
        if !rm {
            ui.request_animation_frame();
        }
        let elapsed_s: f32 = max(0.0, (now - m.started_at_secs) as f32);
        let cyc = elapsed_s / 1.4;
        let phase: f32 = cyc - floor(cyc);
        let top_w = min(260.0, max(80.0, m.measured_width));
        let left_w = min(STACK_W, max(80.0, m.measured_width * 0.42));
        return kui_ui::div(ui)
            .id_u64(base)
            .role(kgpui::Role.Region)
            .aria_label(tr_zh(zh, "Scheduled runs loading", "正在加载本周排期"))
            .w_full()
            .flex_row()
            .justify_center()
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .max_w(BOARD_MAX_W)
                    .flex_col()
                    .gap(12.0)
                    .child(kui::pro_skeleton_bar_shimmer(ui, top_w, 22.0, 5.0, phase))
                    .child(
                        kui_ui::div(ui)
                            .w_full()
                            .flex_row()
                            .gap(12.0)
                            .child(kui::pro_skeleton_bar_shimmer(ui, left_w, 420.0, 12.0, phase + 0.1).flex_none())
                            .child(kui::pro_skeleton_bar_shimmer(ui, 560.0, 420.0, 12.0, phase + 0.2).flex_1().max_w(560.0)),
                    ),
            );
    }

    // 2. Process interactions (including empty-state CTA click)
    handle_interactions(m, ui, base, zh, rm);

    // 3. Empty backlog state (1:1 Rust L841-871)
    if m.empty || m.tasks.len == 0 {
        let cta_lbl = tr_zh(zh, "Load weekly backlog", "加载本周任务栈");
        let cta_btn = srn_tactile(
            ui,
            TactileCfg {
                eid: load_week_eid(base),
                radius: 7.0,
                rest_bg: p.card,
                hover_bg: p.chip_hover,
                rest_border: p.line_strong,
                hover_border: p.line_strong,
                selected: false,
                fill_width: false,
            },
            cta_lbl,
            kui_ui::div(ui)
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
                ),
            p,
            rm,
        );
        return kui_ui::div(ui)
            .id_u64(base)
            .role(kgpui::Role.Region)
            .aria_label(tr_zh(zh, "Scheduled runs empty", "本周暂无待排期任务"))
            .w_full()
            .flex_row()
            .justify_center()
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .max_w(BOARD_MAX_W)
                    .p(28.0)
                    .rounded(12.0)
                    .bg(card_bg)
                    .border_1()
                    .border_color(p.line)
                    .flex_col()
                    .items_center()
                    .justify_center()
                    .gap(10.0)
                    .child(
                        kui_ui::div(ui)
                            .size(40.0)
                            .rounded(10.0)
                            .bg(p.subtle)
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .child(kui::pro_icon(ui, kui::ProIcon.Calendar, 20.0, p.muted)),
                    )
                    .child(
                        kui_ui::text_el(ui, tr_zh(zh, "No agent tasks queued this week", "本周暂无待排期任务"))
                            .text_size(14.0)
                            .font_medium()
                            .text_color(p.ink)
                            .text_center(),
                    )
                    .child(
                        kui_ui::text_el(
                            ui,
                            tr_zh(
                                zh,
                                "Queue coding or research tasks to pack them into session quota windows.",
                                "添加编码或调研任务，系统将自动填补配额空隙并跨窗口拆分超长任务。",
                            ),
                        )
                        .text_size(13.0)
                        .text_color(p.muted)
                        .text_center(),
                    )
                    .child(kui_ui::div(ui).mt(4.0).child(cta_btn)),
            );
    }

    // 4. Compute week plan, hover state, and fly-in animation age
    let wp = plan(m);
    sync_hovered_slot(m, ui, base, wp);
    let pack_age, pack_moving = m.pack_clock.time(PACK_WINDOW_SECS, rm);
    if pack_moving {
        ui.request_animation_frame();
    }

    // 5. Build top bar, left stack, week grid, and inspector bar
    let top_bar = build_top_bar(ui, p, base, m, card_bg, zh, rm);
    let left_stack = build_left_stack(ui, p, base, m, wp, card_bg, lane_bg, zh, rm);
    let week_col = build_week_grid(ui, p, base, m, wp, card_bg, well_bg, pack_age, zh, rm);
    let insp_el, show_insp = build_inspector_bar(ui, p, base, m, wp, card_bg, zh, rm);

    let body = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_start()
        .gap(12.0)
        .child(left_stack)
        .child(week_col);

    var board = kui_ui::div(ui)
        .id_u64(board_box_eid(base))
        .relative()
        .w_full()
        .max_w(BOARD_MAX_W)
        .flex_col()
        .child(top_bar)
        .child(body);

    if show_insp {
        board = board.child(insp_el);
    }

    // 6. Overlay timed toast (expires cleanly at 2.60s even under `rm`, never pushes height)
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
            board = board.child(toast_el);
        }
    }

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Region)
        .aria_label(tr_zh(zh, "Scheduled runs board", "每周排期面板"))
        .w_full()
        .flex_row()
        .justify_center()
        .child(board)
}

// Backwards-compatible alternate argument-order overload.
fn render(ui: kui_ui::Ui&, m: ScheduledRuns&) -> kui_ui::El {
    render(m, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: ScheduledRuns[16] = [ScheduledRuns {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("scheduled-runs"); }
    var out: u8[..48] = [];
    format(out, "scheduled-runs-", slot);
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
