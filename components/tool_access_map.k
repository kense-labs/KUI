// ToolAccessMap — Multi-agent radial/hub tool access map with live rounded elbow pulses,
// failure badges, hover spotlight & wire illumination springs, responsive narrow stacking,
// and per-tool call history & live editable `kui::Editor` replay drawer.
// 1:1 source-level, visual, layout, motion, keyboard, responsive, ARIA, and interaction pure-K port of:
//   - KUI registry/src/components/tool_access_map.rs (commit 1bc549e)
//   - KUI apps/story/src/extra_story/affect_pro.rs ("tool-access-map")

namespace kui_tool_access_map;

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
import primitives.editor;
import primitives.family;
import primitives.pro_icons;
import primitives.clipboard;
import components.pro_chrome;

// --- Constants & Capacity Limits (1:1 with tool_access_map.rs) ---

const MAX_MAP_W: f32 = 720.0;
const NARROW_BREAKPOINT: f32 = 540.0;
const ROW_PITCH: f32 = 58.0;
const TOOL_CARD_H: f32 = 46.0;
const TOOL_CARD_HALF_H: f32 = 23.0;
const TOOL_CARD_W: f32 = 138.0;
const AGENT_HUB_W: f32 = 206.0;
const AGENT_HUB_EST_H: f32 = 86.0;
const MAP_MIN_H: f32 = 296.0;
const PULSE_PERIOD_S: f32 = 1.30;
const REPLAY_DELAY_S: f64 = 0.85;
const TAU_F32: f32 = 6.28318530718;
const FRAC_PI_2_F32: f32 = 1.57079632679;

const MAX_TOOLS: i64 = 16;
const MAX_AGENTS: i64 = 12;
const MAX_GRANTS_POOL: i64 = 64;
const MAX_CALLS_POOL: i64 = 64;
const MAX_EVENTS: i64 = 32;

const HUB_MARK_SVG: const u8[:] = "<path d=\"M8.4 12H4.2M15.6 12h4.2M12 8.4V4.5M12 15.6v3.9\" stroke=\"currentColor\" stroke-width=\"1.9\" stroke-linecap=\"round\" opacity=\"0.5\"/><rect x=\"7.8\" y=\"7.8\" width=\"8.4\" height=\"8.4\" rx=\"2.2\" fill=\"currentColor\"/><circle cx=\"3.2\" cy=\"12\" r=\"2\" fill=\"currentColor\"/><circle cx=\"20.8\" cy=\"12\" r=\"2\" fill=\"currentColor\"/>";

const DEFAULT_FALLBACK_INPUT: const u8[:] = "{\n  \"ping\": true\n}";
const REDUCED_REPLAY_OUTPUT: const u8[:] = "{\n  \"replayed\": true,\n  \"ok\": true\n}";
const ASYNC_REPLAY_OUTPUT: const u8[:] = "{\n  \"replayed\": true,\n  \"status\": 200,\n  \"verified\": true\n}";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:tool_access_map:slot0",  "demo:tool_access_map:slot1",
    "demo:tool_access_map:slot2",  "demo:tool_access_map:slot3",
    "demo:tool_access_map:slot4",  "demo:tool_access_map:slot5",
    "demo:tool_access_map:slot6",  "demo:tool_access_map:slot7",
    "demo:tool_access_map:slot8",  "demo:tool_access_map:slot9",
    "demo:tool_access_map:slot10", "demo:tool_access_map:slot11",
    "demo:tool_access_map:slot12", "demo:tool_access_map:slot13",
    "demo:tool_access_map:slot14", "demo:tool_access_map:slot15",
];

// --- ElementId Helpers (matching `pro_eid(&self.id, ...)` in tool_access_map.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn eid_pair(base: u64, prefix: const u8[:], key: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_child(base, prefix), key)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "tool-access-map" })
}

fn restore_tam_eid(base: u64) -> u64 { eid_key(base, "restore-tam") }
fn acc_cnt_eid(base: u64) -> u64 { eid_key(base, "tam-acc-cnt") }
fn call_cnt_eid(base: u64) -> u64 { eid_key(base, "tam-call-cnt") }
fn agent_tabs_eid(base: u64) -> u64 { eid_key(base, "agent-tabs") }
fn hub_vtx_eid(base: u64) -> u64 { eid_key(base, "hub-agent-vtx") }
fn hub_agent_card_eid(base: u64) -> u64 { eid_key(base, "hub-agent-card") }
fn calls_drawer_eid(base: u64) -> u64 { eid_key(base, "calls-drawer") }
fn calls_list_eid(base: u64) -> u64 { eid_key(base, "calls-list") }
fn drawer_back_eid(base: u64) -> u64 { eid_key(base, "drawer-back") }
fn drawer_call_cnt_eid(base: u64) -> u64 { eid_key(base, "drawer-call-cnt") }
fn drawer_pres_eid(base: u64) -> u64 { eid_key(base, "drawer-pres") }
fn input_editor_eid(base: u64) -> u64 { eid_key(base, "input-editor") }
fn input_wrap_eid(base: u64) -> u64 { eid_key(base, "input-editor-wrap") }
fn wait_out_eid(base: u64) -> u64 { eid_key(base, "wait-out") }
fn out_scroll_eid(base: u64) -> u64 { eid_key(base, "out-scroll") }
fn out_box_vtx_eid(base: u64) -> u64 { eid_key(base, "out-box-vtx") }
fn reset_in_eid(base: u64) -> u64 { eid_key(base, "reset-in") }
fn replay_btn_eid(base: u64) -> u64 { eid_key(base, "replay-btn") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "tam-toast") }
fn wires_canvas_eid(base: u64) -> u64 { eid_key(base, "tam-wires") }
fn map_box_eid(base: u64) -> u64 { eid_key(base, "tam-map-box") }

fn atab_eid(base: u64, aid: const u8[:]) -> u64 { eid_pair(base, "atab", aid) }
fn hub_done_eid(base: u64, aid: const u8[:]) -> u64 { eid_pair(base, "hub-done", aid) }
fn tmap_tool_eid(base: u64, tid: const u8[:]) -> u64 { eid_pair(base, "tmap", tid) }
fn tmap_vis_eid(base: u64, tid: const u8[:]) -> u64 { eid_pair(base, "tmap-vis", tid) }
fn tmap_spt_eid(base: u64, tid: const u8[:]) -> u64 { eid_pair(base, "tmap-spt", tid) }
fn crow_eid(base: u64, cid: const u8[:]) -> u64 { eid_pair(base, "crow", cid) }
fn crow_chk_eid(base: u64, cid: const u8[:]) -> u64 { eid_pair(base, "crow-chk", cid) }

// --- UTF-8 Safe Bounded Buffers, Strings, Shadows & Math Helpers ---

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

fn buf160(src: const u8[:]) -> u8[..160] {
    var out: u8[..160] = [];
    let n = utf8_clip(src, 160);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf256(src: const u8[:]) -> u8[..256] {
    var out: u8[..256] = [];
    let n = utf8_clip(src, 256);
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

fn eq_ascii_ci(lhs: const u8[:], rhs: const u8[:]) -> bool {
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
    ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r'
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

fn key_is_escape(kn: const u8[:]) -> bool {
    kn == "Escape" || kn == "escape"
}

fn key_is_return(kn: const u8[:]) -> bool {
    kn == "Return" || kn == "Enter" || kn == "enter"
}

fn key_is_left(kn: const u8[:]) -> bool {
    kn == "Left" || kn == "ArrowLeft" || kn == "left"
}

fn key_is_right(kn: const u8[:]) -> bool {
    kn == "Right" || kn == "ArrowRight" || kn == "right"
}

fn tam_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.045), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn tam_shadow_xs() -> kgpui::BoxShadow {
    kui_ui::box_shadow(kgpui::black().opacity(0.045), kui_ui::point(0.0, 1.0), 2.5, 0.0)
}

fn format_duration(ms: i64) -> u8[..16] {
    var out: u8[..16] = [];
    let clamped = max(0, ms);
    if clamped >= 1000 {
        let tenths = (clamped + 50) / 100;
        let whole = tenths / 10;
        let frac = tenths % 10;
        format(out, whole);
        out.push('.');
        format(out, frac);
        out.push('s');
    } else {
        format(out, clamped);
        out.append("ms");
    }
    out
}

// Collapse multiline JSON/CLI payload to single compact line (1:1 with Rust `lines().map(str::trim).join(" ")`).
fn compact_input_line(src: const u8[:]) -> u8[..256] {
    var out: u8[..256] = [];
    var pos: i64 = 0;
    var first_line = true;
    while pos < src.len {
        var line_end = pos;
        while line_end < src.len && src[line_end] != 10 {
            line_end += 1;
        }
        var lo = pos;
        var hi = line_end;
        while lo < hi && is_ascii_ws(src[lo]) { lo += 1; }
        while hi > lo && is_ascii_ws(src[hi - 1]) { hi -= 1; }
        if !first_line && out.len + 1 <= 256 {
            out.push(' ');
        }
        first_line = false;
        let rem = 256 - out.len;
        if hi > lo && rem > 0 {
            let take = utf8_clip(src[lo..hi], rem);
            if take > 0 {
                out.append(src[lo..(lo + take)]);
            }
        }
        pos = line_end + 1;
    }
    out
}

fn localize_str(src: const u8[:], zh: bool) -> const u8[:] {
    if !zh { return src; }
    if src == "Tool access" { return "工具访问图谱"; }
    if src == "Researcher" { return "调研代理"; }
    if src == "Coder" { return "编码代理"; }
    if src == "Writer" { return "撰写代理"; }
    if src == "Analyst" { return "分析代理"; }
    if src == "Web search" { return "网页检索"; }
    if src == "Database" { return "数据库"; }
    if src == "Terminal" { return "终端"; }
    if src == "Build the pricing page and wire up checkout" {
        return "构建新定价页面并接入结账流程";
    }
    if src == "Audit checkout docs and collect Stripe Billing webhook edge cases" {
        return "梳理结账文档并汇总 Stripe 订阅回调边界情况";
    }
    if src == "Draft changelog and customer announcement for #launch-review" {
        return "起草更新日志与客户发布公告并提交 #launch-review";
    }
    if src == "Join Stripe trial conversions with HubSpot enterprise deals" {
        return "关联分析 Stripe 试用转化与 HubSpot 企业商机";
    }
    src
}

// --- Public Data Types & Enums (1:1 with tool_access_map.rs L155-361) ---

enum AccessRunStatus {
    Queued,
    Running,
    Waiting,
    Done,
    Failed,
}

fn status_code(st: AccessRunStatus) -> i64 {
    match st {
        Queued => 0,
        Running => 1,
        Waiting => 2,
        Done => 3,
        Failed => 4,
    }
}

enum ToolStand {
    NoAccess,
    Idle,
    Used,
    ActiveNow,
    Failed,
}

struct AccessTool {
    id: u8[..32] = [],
    name: u8[..64] = [],
    description: u8[..160] = [],
}

fn access_tool_new(id: const u8[:], name: const u8[:], description: const u8[:]) -> AccessTool {
    AccessTool {
        id: buf32(id),
        name: buf64(name),
        description: buf160(description),
    }
}

struct ToolCallRecord {
    id: u8[..32] = [],
    status: AccessRunStatus = AccessRunStatus.Done,
    input: u8[..256] = [],
    output: u8[..256] = [],
    at: u8[..16] = [],
    has_duration_ms: bool = false,
    duration_ms: i64 = 0,
    replay: bool = false,
}

fn call_done(
    id: const u8[:],
    input: const u8[:],
    output: const u8[:],
    at: const u8[:],
    duration_ms: i64,
) -> ToolCallRecord {
    ToolCallRecord {
        id: buf32(id),
        status: AccessRunStatus.Done,
        input: buf256(input),
        output: buf256(output),
        at: buf16(at),
        has_duration_ms: true,
        duration_ms: max(0, duration_ms),
        replay: false,
    }
}

fn call_running(id: const u8[:], input: const u8[:], at: const u8[:]) -> ToolCallRecord {
    ToolCallRecord {
        id: buf32(id),
        status: AccessRunStatus.Running,
        input: buf256(input),
        output: [],
        at: buf16(at),
        has_duration_ms: false,
        duration_ms: 0,
        replay: false,
    }
}

fn call_failed(
    id: const u8[:],
    input: const u8[:],
    error: const u8[:],
    at: const u8[:],
    duration_ms: i64,
) -> ToolCallRecord {
    ToolCallRecord {
        id: buf32(id),
        status: AccessRunStatus.Failed,
        input: buf256(input),
        output: buf256(error),
        at: buf16(at),
        has_duration_ms: true,
        duration_ms: max(0, duration_ms),
        replay: false,
    }
}

fn with_replay(rec: ToolCallRecord, replay: bool) -> ToolCallRecord {
    var out = rec;
    out.replay = replay;
    out
}

struct AgentToolAccess {
    tool_id: u8[..32] = [],
    calls: ToolCallRecord[..4] = [],
}

fn agent_tool_access_new(tool_id: const u8[:], calls: const ToolCallRecord[:]) -> AgentToolAccess {
    var out = AgentToolAccess { tool_id: buf32(tool_id), .. };
    let n = min(calls.len, 4);
    out.calls.resize(n, ToolCallRecord {});
    var idx: i64 = 0;
    while idx < n {
        out.calls[idx] = calls[idx];
        idx += 1;
    }
    out
}

fn agent_tool_access_empty(tool_id: const u8[:]) -> AgentToolAccess {
    AgentToolAccess { tool_id: buf32(tool_id), .. }
}

struct MapAgent {
    id: u8[..32] = [],
    name: u8[..64] = [],
    model: u8[..64] = [],
    status: AccessRunStatus = AccessRunStatus.Done,
    task: u8[..160] = [],
    tools: AgentToolAccess[..9] = [],
}

fn map_agent_new(
    id: const u8[:],
    name: const u8[:],
    model: const u8[:],
    status: AccessRunStatus,
    task: const u8[:],
) -> MapAgent {
    MapAgent {
        id: buf32(id),
        name: buf64(name),
        model: buf64(model),
        status: status,
        task: buf160(task),
        ..
    }
}

fn with_tools(ag: MapAgent, tools: const AgentToolAccess[:]) -> MapAgent {
    var out = ag;
    let n = min(tools.len, 9);
    out.tools.resize(n, AgentToolAccess {});
    var idx: i64 = 0;
    while idx < n {
        out.tools[idx] = tools[idx];
        idx += 1;
    }
    out
}

enum ToolAccessMapEvent {
    None,
    AgentChanged { agent_id: u8[..32] },
    ToolOpened { has_tool: bool, tool_id: u8[..32] },
    CallSelected { tool_id: u8[..32], call_id: u8[..32] },
    Replayed {
        agent_id: u8[..32],
        tool_id: u8[..32],
        source_call_id: u8[..32],
        new_call_id: u8[..32],
        input: u8[..256],
    },
}

// --- Internal Compact Storage Records (keeps ToolAccessMap lean & arbitrary-replay safe) ---

struct AgentMeta {
    id: u8[..32] = [],
    name: u8[..64] = [],
    model: u8[..64] = [],
    status: AccessRunStatus = AccessRunStatus.Done,
    task: u8[..160] = [],
}

struct GrantEntry {
    agent_idx: i64 = 0,
    tool_id: u8[..32] = [],
}

struct CallEntry {
    agent_idx: i64 = 0,
    tool_id: u8[..32] = [],
    rec: ToolCallRecord = ToolCallRecord {},
}

struct WireSpec {
    tx: f32 = 0.0,
    ty: f32 = 0.0,
    stand: ToolStand = ToolStand.NoAccess,
    vis: f32 = 1.0,
    spt: f32 = 0.0,
}

// --- Default Catalog & Agents (1:1 with tool_access_map.rs L363-572) ---

fn default_tools() -> AccessTool[..16] {
    var out: AccessTool[..16] = [];
    out.resize(9, AccessTool {});
    out[0] = access_tool_new("github", "GitHub", "Branches, pull requests, and repository commits");
    out[1] = access_tool_new("terminal", "Terminal", "Sandboxed workspace shell commands");
    out[2] = access_tool_new("stripe", "Stripe", "Prices, products, and checkout test sessions");
    out[3] = access_tool_new("figma", "Figma", "Design tokens and component frame specs");
    out[4] = access_tool_new("database", "Database", "Read-only staging SQL queries");
    out[5] = access_tool_new("web", "Web search", "Live documentation and package lookups");
    out[6] = access_tool_new("notion", "Notion", "Product specs and launch checklists");
    out[7] = access_tool_new("slack", "Slack", "Channel updates and review pings");
    out[8] = access_tool_new("hubspot", "HubSpot", "Enterprise pipeline and account records");
    out
}

fn default_agents() -> MapAgent[..6] {
    var out: MapAgent[..6] = [];
    out.resize(4, MapAgent {});

    // 0: Researcher
    var r_web: ToolCallRecord[2] = [
        call_done(
            "r1",
            "{\n  \"query\": \"stripe checkout session subscription_data trial_period_days\"\n}",
            "{\n  \"hits\": 6,\n  \"top\": \"docs.stripe.com/api/checkout/sessions/create\"\n}",
            "0:08",
            410,
        ),
        call_done(
            "r2",
            "{\n  \"query\": \"idempotency keys webhook retry backoff\"\n}",
            "{\n  \"hits\": 4,\n  \"top\": \"docs.stripe.com/webhooks/best-practices\"\n}",
            "0:19",
            360,
        ),
    ];
    var r_notion: ToolCallRecord[1] = [
        call_done(
            "r3",
            "{\n  \"page\": \"Q4 Pricing Launch Spec\"\n}",
            "{\n  \"sections\": [\"Tiers\", \"Annual discount\", \"Trial banner\"]\n}",
            "0:27",
            290,
        ),
    ];
    var r_grants: AgentToolAccess[4] = [
        agent_tool_access_new("web", r_web),
        agent_tool_access_new("notion", r_notion),
        agent_tool_access_empty("github"),
        agent_tool_access_empty("figma"),
    ];
    out[0] = map_agent_new(
        "researcher",
        "Researcher",
        "Claude Opus 4.6",
        AccessRunStatus.Done,
        "Audit checkout docs and collect Stripe Billing webhook edge cases",
    ).with_tools(r_grants);

    // 1: Coder
    var c_gh: ToolCallRecord[2] = [
        call_done(
            "c1",
            "{\n  \"action\": \"create_branch\",\n  \"branch\": \"feat/pricing-checkout\"\n}",
            "{\n  \"ref\": \"refs/heads/feat/pricing-checkout\",\n  \"sha\": \"9c4b1e2\"\n}",
            "0:12",
            450,
        ),
        call_done(
            "c2",
            "{\n  \"action\": \"commit_files\",\n  \"files\": [\"app/pricing/page.tsx\", \"lib/stripe.ts\"]\n}",
            "{\n  \"commit\": \"a81d04f\",\n  \"changed\": 2\n}",
            "0:34",
            520,
        ),
    ];
    var c_term: ToolCallRecord[2] = [
        call_done(
            "c3",
            "{\n  \"cmd\": \"pnpm typecheck\"\n}",
            "{\n  \"exit_code\": 0,\n  \"stdout\": \"Checked 84 files in 1.4s\"\n}",
            "0:41",
            1420,
        ),
        call_running(
            "c4",
            "{\n  \"cmd\": \"pnpm test --filter checkout\"\n}",
            "0:52",
        ),
    ];
    var c_stripe: ToolCallRecord[1] = [
        call_done(
            "c5",
            "{\n  \"action\": \"list_prices\",\n  \"product\": \"prod_team_tier\"\n}",
            "{\n  \"monthly\": \"price_1Q9m24\",\n  \"annual\": \"price_1Q9mYr\"\n}",
            "0:24",
            730,
        ),
    ];
    var c_figma: ToolCallRecord[1] = [
        call_done(
            "c6",
            "{\n  \"node_id\": \"418:2091\",\n  \"frame\": \"Pricing / Desktop\"\n}",
            "{\n  \"columns\": 3,\n  \"radius\": 8,\n  \"gap\": 16\n}",
            "0:06",
            1200,
        ),
    ];
    var c_db: ToolCallRecord[1] = [
        call_failed(
            "c7",
            "{\n  \"sql\": \"ALTER TABLE subscriptions ADD COLUMN seat_cap INT\"\n}",
            "ERROR 42501: permission denied — staging connection is read-only",
            "0:46",
            280,
        ),
    ];
    var c_grants: AgentToolAccess[6] = [
        agent_tool_access_new("github", c_gh),
        agent_tool_access_new("terminal", c_term),
        agent_tool_access_new("stripe", c_stripe),
        agent_tool_access_new("figma", c_figma),
        agent_tool_access_new("database", c_db),
        agent_tool_access_empty("web"),
    ];
    out[1] = map_agent_new(
        "coder",
        "Coder",
        "GPT-5.4",
        AccessRunStatus.Running,
        "Build the pricing page and wire up checkout",
    ).with_tools(c_grants);

    // 2: Writer
    var w_notion: ToolCallRecord[1] = [
        call_done(
            "w1",
            "{\n  \"action\": \"create_draft\",\n  \"title\": \"Pricing 2.0 Changelog\"\n}",
            "{\n  \"doc_id\": \"ntn_892a\",\n  \"words\": 410\n}",
            "1:04",
            610,
        ),
    ];
    var w_slack: ToolCallRecord[1] = [
        call_done(
            "w2",
            "{\n  \"channel\": \"#launch-review\",\n  \"preview_only\": true\n}",
            "{\n  \"queued_for_approval\": true\n}",
            "1:12",
            340,
        ),
    ];
    var w_grants: AgentToolAccess[3] = [
        agent_tool_access_new("notion", w_notion),
        agent_tool_access_new("slack", w_slack),
        agent_tool_access_empty("figma"),
    ];
    out[2] = map_agent_new(
        "writer",
        "Writer",
        "Claude Sonnet 4.5",
        AccessRunStatus.Waiting,
        "Draft changelog and customer announcement for #launch-review",
    ).with_tools(w_grants);

    // 3: Analyst
    var a_db: ToolCallRecord[1] = [
        call_done(
            "a1",
            "{\n  \"sql\": \"SELECT plan, COUNT(*) FROM trials GROUP BY 1\"\n}",
            "{\n  \"rows\": [[\"pro\", 312], [\"team\", 94]]\n}",
            "0:18",
            310,
        ),
    ];
    var a_hs: ToolCallRecord[1] = [
        call_failed(
            "a2",
            "{\n  \"endpoint\": \"/crm/v3/objects/deals/search\"\n}",
            "HTTP 401: OAuth token expired for workspace lumen-prod",
            "0:29",
            490,
        ),
    ];
    var a_grants: AgentToolAccess[3] = [
        agent_tool_access_new("database", a_db),
        agent_tool_access_new("hubspot", a_hs),
        agent_tool_access_empty("stripe"),
    ];
    out[3] = map_agent_new(
        "analyst",
        "Analyst",
        "Gemini 2.5 Pro",
        AccessRunStatus.Failed,
        "Join Stripe trial conversions with HubSpot enterprise deals",
    ).with_tools(a_grants);

    out
}

// --- Main Component State (`ToolAccessMap` + backwards-compatible `type State = ToolAccessMap`) ---

struct ToolAccessMap {
    id: u8[..48] = [],
    title: u8[..96] = [],
    tools: AccessTool[..16] = [],
    agents: AgentMeta[..12] = [],
    grants: GrantEntry[..64] = [],
    calls: CallEntry[..64] = [],

    active_agent_id: u8[..32] = [],
    has_hovered_tool: bool = false,
    hovered_tool_id: u8[..32] = [],
    hovered_agent_hub: bool = false,

    has_open_tool: bool = false,
    open_tool_id: u8[..32] = [],
    has_last_open_tool: bool = false,
    last_open_tool_id: u8[..32] = [],
    has_selected_call: bool = false,
    selected_call_id: u8[..32] = [],

    input_editor: kui::Editor = kui::Editor { .. },
    has_editor_seeded_key: bool = false,
    editor_seeded_key: u8[..128] = [],
    has_edited_input: bool = false,
    edited_input: u8[..256] = [],

    has_pending_replay: bool = false,
    pending_agent_id: u8[..32] = [],
    pending_tool_id: u8[..32] = [],
    pending_call_id: u8[..32] = [],
    pending_started: f64 = 0.0,
    replay_seq: i64 = 0,

    boot_at: f64 = 0.0,
    clock_initialized: bool = false,
    measured_width: f32 = 680.0,
    last_viewport_w: f32 = 0.0,

    has_toast: bool = false,
    toast_msg: u8[..96] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},

    loading: bool = false,
    empty: bool = false,
    event_log: ToolAccessMapEvent[..32] = [],
}

type State = ToolAccessMap;

// Populate default agents, grants, and calls directly into `m` with minimal stack footprint.
fn load_default_agents_into(m: ToolAccessMap&) {
    m.agents.resize(4, AgentMeta {});
    m.agents[0] = AgentMeta {
        id: buf32("researcher"),
        name: buf64("Researcher"),
        model: buf64("Claude Opus 4.6"),
        status: AccessRunStatus.Done,
        task: buf160("Audit checkout docs and collect Stripe Billing webhook edge cases"),
    };
    m.agents[1] = AgentMeta {
        id: buf32("coder"),
        name: buf64("Coder"),
        model: buf64("GPT-5.4"),
        status: AccessRunStatus.Running,
        task: buf160("Build the pricing page and wire up checkout"),
    };
    m.agents[2] = AgentMeta {
        id: buf32("writer"),
        name: buf64("Writer"),
        model: buf64("Claude Sonnet 4.5"),
        status: AccessRunStatus.Waiting,
        task: buf160("Draft changelog and customer announcement for #launch-review"),
    };
    m.agents[3] = AgentMeta {
        id: buf32("analyst"),
        name: buf64("Analyst"),
        model: buf64("Gemini 2.5 Pro"),
        status: AccessRunStatus.Failed,
        task: buf160("Join Stripe trial conversions with HubSpot enterprise deals"),
    };

    m.grants.resize(16, GrantEntry {});
    // Researcher: web, notion, github, figma
    m.grants[0] = GrantEntry { agent_idx: 0, tool_id: buf32("web") };
    m.grants[1] = GrantEntry { agent_idx: 0, tool_id: buf32("notion") };
    m.grants[2] = GrantEntry { agent_idx: 0, tool_id: buf32("github") };
    m.grants[3] = GrantEntry { agent_idx: 0, tool_id: buf32("figma") };
    // Coder: github, terminal, stripe, figma, database, web
    m.grants[4] = GrantEntry { agent_idx: 1, tool_id: buf32("github") };
    m.grants[5] = GrantEntry { agent_idx: 1, tool_id: buf32("terminal") };
    m.grants[6] = GrantEntry { agent_idx: 1, tool_id: buf32("stripe") };
    m.grants[7] = GrantEntry { agent_idx: 1, tool_id: buf32("figma") };
    m.grants[8] = GrantEntry { agent_idx: 1, tool_id: buf32("database") };
    m.grants[9] = GrantEntry { agent_idx: 1, tool_id: buf32("web") };
    // Writer: notion, slack, figma
    m.grants[10] = GrantEntry { agent_idx: 2, tool_id: buf32("notion") };
    m.grants[11] = GrantEntry { agent_idx: 2, tool_id: buf32("slack") };
    m.grants[12] = GrantEntry { agent_idx: 2, tool_id: buf32("figma") };
    // Analyst: database, hubspot, stripe
    m.grants[13] = GrantEntry { agent_idx: 3, tool_id: buf32("database") };
    m.grants[14] = GrantEntry { agent_idx: 3, tool_id: buf32("hubspot") };
    m.grants[15] = GrantEntry { agent_idx: 3, tool_id: buf32("stripe") };

    m.calls.resize(14, CallEntry {});
    m.calls[0] = CallEntry {
        agent_idx: 0,
        tool_id: buf32("web"),
        rec: call_done(
            "r1",
            "{\n  \"query\": \"stripe checkout session subscription_data trial_period_days\"\n}",
            "{\n  \"hits\": 6,\n  \"top\": \"docs.stripe.com/api/checkout/sessions/create\"\n}",
            "0:08",
            410,
        ),
    };
    m.calls[1] = CallEntry {
        agent_idx: 0,
        tool_id: buf32("web"),
        rec: call_done(
            "r2",
            "{\n  \"query\": \"idempotency keys webhook retry backoff\"\n}",
            "{\n  \"hits\": 4,\n  \"top\": \"docs.stripe.com/webhooks/best-practices\"\n}",
            "0:19",
            360,
        ),
    };
    m.calls[2] = CallEntry {
        agent_idx: 0,
        tool_id: buf32("notion"),
        rec: call_done(
            "r3",
            "{\n  \"page\": \"Q4 Pricing Launch Spec\"\n}",
            "{\n  \"sections\": [\"Tiers\", \"Annual discount\", \"Trial banner\"]\n}",
            "0:27",
            290,
        ),
    };
    m.calls[3] = CallEntry {
        agent_idx: 1,
        tool_id: buf32("github"),
        rec: call_done(
            "c1",
            "{\n  \"action\": \"create_branch\",\n  \"branch\": \"feat/pricing-checkout\"\n}",
            "{\n  \"ref\": \"refs/heads/feat/pricing-checkout\",\n  \"sha\": \"9c4b1e2\"\n}",
            "0:12",
            450,
        ),
    };
    m.calls[4] = CallEntry {
        agent_idx: 1,
        tool_id: buf32("github"),
        rec: call_done(
            "c2",
            "{\n  \"action\": \"commit_files\",\n  \"files\": [\"app/pricing/page.tsx\", \"lib/stripe.ts\"]\n}",
            "{\n  \"commit\": \"a81d04f\",\n  \"changed\": 2\n}",
            "0:34",
            520,
        ),
    };
    m.calls[5] = CallEntry {
        agent_idx: 1,
        tool_id: buf32("terminal"),
        rec: call_done(
            "c3",
            "{\n  \"cmd\": \"pnpm typecheck\"\n}",
            "{\n  \"exit_code\": 0,\n  \"stdout\": \"Checked 84 files in 1.4s\"\n}",
            "0:41",
            1420,
        ),
    };
    m.calls[6] = CallEntry {
        agent_idx: 1,
        tool_id: buf32("terminal"),
        rec: call_running(
            "c4",
            "{\n  \"cmd\": \"pnpm test --filter checkout\"\n}",
            "0:52",
        ),
    };
    m.calls[7] = CallEntry {
        agent_idx: 1,
        tool_id: buf32("stripe"),
        rec: call_done(
            "c5",
            "{\n  \"action\": \"list_prices\",\n  \"product\": \"prod_team_tier\"\n}",
            "{\n  \"monthly\": \"price_1Q9m24\",\n  \"annual\": \"price_1Q9mYr\"\n}",
            "0:24",
            730,
        ),
    };
    m.calls[8] = CallEntry {
        agent_idx: 1,
        tool_id: buf32("figma"),
        rec: call_done(
            "c6",
            "{\n  \"node_id\": \"418:2091\",\n  \"frame\": \"Pricing / Desktop\"\n}",
            "{\n  \"columns\": 3,\n  \"radius\": 8,\n  \"gap\": 16\n}",
            "0:06",
            1200,
        ),
    };
    m.calls[9] = CallEntry {
        agent_idx: 1,
        tool_id: buf32("database"),
        rec: call_failed(
            "c7",
            "{\n  \"sql\": \"ALTER TABLE subscriptions ADD COLUMN seat_cap INT\"\n}",
            "ERROR 42501: permission denied — staging connection is read-only",
            "0:46",
            280,
        ),
    };
    m.calls[10] = CallEntry {
        agent_idx: 2,
        tool_id: buf32("notion"),
        rec: call_done(
            "w1",
            "{\n  \"action\": \"create_draft\",\n  \"title\": \"Pricing 2.0 Changelog\"\n}",
            "{\n  \"doc_id\": \"ntn_892a\",\n  \"words\": 410\n}",
            "1:04",
            610,
        ),
    };
    m.calls[11] = CallEntry {
        agent_idx: 2,
        tool_id: buf32("slack"),
        rec: call_done(
            "w2",
            "{\n  \"channel\": \"#launch-review\",\n  \"preview_only\": true\n}",
            "{\n  \"queued_for_approval\": true\n}",
            "1:12",
            340,
        ),
    };
    m.calls[12] = CallEntry {
        agent_idx: 3,
        tool_id: buf32("database"),
        rec: call_done(
            "a1",
            "{\n  \"sql\": \"SELECT plan, COUNT(*) FROM trials GROUP BY 1\"\n}",
            "{\n  \"rows\": [[\"pro\", 312], [\"team\", 94]]\n}",
            "0:18",
            310,
        ),
    };
    m.calls[13] = CallEntry {
        agent_idx: 3,
        tool_id: buf32("hubspot"),
        rec: call_failed(
            "a2",
            "{\n  \"endpoint\": \"/crm/v3/objects/deals/search\"\n}",
            "HTTP 401: OAuth token expired for workspace lumen-prod",
            "0:29",
            490,
        ),
    };
}

fn new(id: const u8[:] = "tool-access-map") -> ToolAccessMap {
    let base = root_eid(id);
    var out = ToolAccessMap {
        id: buf48(if id.len > 0 { id } else { "tool-access-map" }),
        title: buf96("Tool access"),
        tools: default_tools(),
        active_agent_id: buf32("coder"),
        input_editor: kui::Editor {
            id: input_editor_eid(base),
            mode: kui::InputMode.Multi,
            placeholder: "JSON or command input…",
            ..
        },
        boot_at: kui_ui::now_secs(),
        clock_initialized: true,
        measured_width: 680.0,
        ..
    };
    load_default_agents_into(out);
    out
}

// --- Builders (1:1 with tool_access_map.rs L657-696) ---

fn with_title(m: ToolAccessMap, title: const u8[:]) -> ToolAccessMap {
    var out = m;
    out.title = buf96(title);
    out
}

fn with_tools(m: ToolAccessMap, tools: const AccessTool[:]) -> ToolAccessMap {
    var out = m;
    let n = min(tools.len, MAX_TOOLS);
    out.tools.resize(n, AccessTool {});
    var idx: i64 = 0;
    while idx < n {
        out.tools[idx] = tools[idx];
        idx += 1;
    }
    out
}

fn with_agents(m: ToolAccessMap, agents: const MapAgent[:]) -> ToolAccessMap {
    var out = m;
    let n = min(agents.len, MAX_AGENTS);
    out.agents.resize(n, AgentMeta {});
    out.grants.resize(0);
    out.calls.resize(0);

    var found_active = false;
    var ai: i64 = 0;
    while ai < n {
        out.agents[ai] = AgentMeta {
            id: agents[ai].id,
            name: agents[ai].name,
            model: agents[ai].model,
            status: agents[ai].status,
            task: agents[ai].task,
        };
        if bytes_eq(agents[ai].id, out.active_agent_id) {
            found_active = true;
        }
        var gi: i64 = 0;
        while gi < agents[ai].tools.len {
            if out.grants.len < MAX_GRANTS_POOL {
                let gl = out.grants.len;
                out.grants.resize(gl + 1, GrantEntry {});
                out.grants[gl] = GrantEntry {
                    agent_idx: ai,
                    tool_id: agents[ai].tools[gi].tool_id,
                };
            }
            var ci: i64 = 0;
            while ci < agents[ai].tools[gi].calls.len {
                if out.calls.len < MAX_CALLS_POOL {
                    let cl = out.calls.len;
                    out.calls.resize(cl + 1, CallEntry {});
                    out.calls[cl] = CallEntry {
                        agent_idx: ai,
                        tool_id: agents[ai].tools[gi].tool_id,
                        rec: agents[ai].tools[gi].calls[ci],
                    };
                }
                ci += 1;
            }
            gi += 1;
        }
        ai += 1;
    }
    if n > 0 && !found_active {
        out.active_agent_id = out.agents[0].id;
    }
    out.has_open_tool = false;
    out.open_tool_id.resize(0);
    out.has_last_open_tool = false;
    out.last_open_tool_id.resize(0);
    out.has_selected_call = false;
    out.selected_call_id.resize(0);
    out.has_editor_seeded_key = false;
    out.has_edited_input = false;
    out
}

fn with_default_agent(m: ToolAccessMap, agent_id: const u8[:]) -> ToolAccessMap {
    var out = m;
    out.active_agent_id = buf32(agent_id);
    out
}

fn with_loading(m: ToolAccessMap, loading: bool) -> ToolAccessMap {
    var out = m;
    out.loading = loading;
    out
}

fn with_empty(m: ToolAccessMap, empty: bool) -> ToolAccessMap {
    var out = m;
    out.empty = empty;
    out
}

// --- Queries, Event Queue & Imperative API (1:1 with tool_access_map.rs L698-831) ---

fn push_event(m: ToolAccessMap&, ev: ToolAccessMapEvent) {
    if m.event_log.len >= MAX_EVENTS { return; }
    let nl = m.event_log.len + 1;
    m.event_log.resize(nl, ToolAccessMapEvent.None);
    m.event_log[nl - 1] = ev;
}

fn drain_events(m: ToolAccessMap&) -> ToolAccessMapEvent[..32] {
    let n = m.event_log.len;
    var out: ToolAccessMapEvent[..32] = [];
    out.resize(n, ToolAccessMapEvent.None);
    var idx: i64 = 0;
    while idx < n {
        out[idx] = m.event_log[idx];
        idx += 1;
    }
    m.event_log.resize(0);
    out
}

fn find_agent_index(m: const ToolAccessMap&, agent_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < m.agents.len {
        if bytes_eq(m.agents[idx].id, agent_id) { return idx; }
        idx += 1;
    }
    -1
}

fn current_agent_index(m: const ToolAccessMap&) -> i64 {
    let found = find_agent_index(m, m.active_agent_id);
    if found >= 0 { return found; }
    if m.agents.len > 0 { return 0; }
    -1
}

fn find_tool_index(m: const ToolAccessMap&, tool_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < m.tools.len {
        if bytes_eq(m.tools[idx].id, tool_id) { return idx; }
        idx += 1;
    }
    -1
}

fn agent_has_tool_idx(m: const ToolAccessMap&, agent_idx: i64, tool_id: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < m.grants.len {
        if m.grants[idx].agent_idx == agent_idx && bytes_eq(m.grants[idx].tool_id, tool_id) {
            return true;
        }
        idx += 1;
    }
    false
}

fn agent_has_tool(m: const ToolAccessMap&, agent_id: const u8[:], tool_id: const u8[:]) -> bool {
    let aidx = find_agent_index(m, agent_id);
    if aidx < 0 { return false; }
    agent_has_tool_idx(m, aidx, tool_id)
}

fn count_calls_for_idx(m: const ToolAccessMap&, agent_idx: i64, tool_id: const u8[:]) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < m.calls.len {
        if m.calls[idx].agent_idx == agent_idx && bytes_eq(m.calls[idx].tool_id, tool_id) {
            cnt += 1;
        }
        idx += 1;
    }
    cnt
}

fn last_call_pool_idx(m: const ToolAccessMap&, agent_idx: i64, tool_id: const u8[:]) -> i64 {
    var last_i: i64 = -1;
    var idx: i64 = 0;
    while idx < m.calls.len {
        if m.calls[idx].agent_idx == agent_idx && bytes_eq(m.calls[idx].tool_id, tool_id) {
            last_i = idx;
        }
        idx += 1;
    }
    last_i
}

fn find_call_pool_idx(
    m: const ToolAccessMap&,
    agent_idx: i64,
    tool_id: const u8[:],
    call_id: const u8[:],
) -> i64 {
    var idx: i64 = 0;
    while idx < m.calls.len {
        if m.calls[idx].agent_idx == agent_idx
            && bytes_eq(m.calls[idx].tool_id, tool_id)
            && bytes_eq(m.calls[idx].rec.id, call_id)
        {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn classify_tool_for_agent(
    m: const ToolAccessMap&,
    agent_idx: i64,
    tool_id: const u8[:],
) -> ToolStand, i64, bool, i64 {
    if !agent_has_tool_idx(m, agent_idx, tool_id) {
        return ToolStand.NoAccess, 0, false, 0;
    }
    var cnt: i64 = 0;
    var any_running = false;
    var last_failed = false;
    var has_last_dur = false;
    var last_dur: i64 = 0;
    var idx: i64 = 0;
    while idx < m.calls.len {
        if m.calls[idx].agent_idx == agent_idx && bytes_eq(m.calls[idx].tool_id, tool_id) {
            cnt += 1;
            if m.calls[idx].rec.status == AccessRunStatus.Running {
                any_running = true;
            }
            last_failed = m.calls[idx].rec.status == AccessRunStatus.Failed;
            if m.calls[idx].rec.has_duration_ms {
                has_last_dur = true;
                last_dur = m.calls[idx].rec.duration_ms;
            }
        }
        idx += 1;
    }
    if cnt == 0 {
        return ToolStand.Idle, 0, false, 0;
    }
    if any_running {
        return ToolStand.ActiveNow, cnt, has_last_dur, last_dur;
    }
    if last_failed {
        return ToolStand.Failed, cnt, has_last_dur, last_dur;
    }
    return ToolStand.Used, cnt, has_last_dur, last_dur;
}

fn active_agent_id(m: const ToolAccessMap&) -> const u8[:] {
    m.active_agent_id
}

fn has_open_tool(m: const ToolAccessMap&) -> bool {
    m.has_open_tool
}

fn open_tool_id(m: const ToolAccessMap&) -> const u8[:], bool {
    if m.has_open_tool {
        return m.open_tool_id, true;
    }
    return "", false;
}

fn selected_call_id(m: const ToolAccessMap&) -> const u8[:], bool {
    if m.has_selected_call {
        return m.selected_call_id, true;
    }
    return "", false;
}

fn agent_tool_call_count(m: const ToolAccessMap&, agent_id: const u8[:], tool_id: const u8[:]) -> i64 {
    let aidx = find_agent_index(m, agent_id);
    if aidx < 0 { return 0; }
    count_calls_for_idx(m, aidx, tool_id)
}

fn current_tool_call_count(m: const ToolAccessMap&, tool_id: const u8[:]) -> i64 {
    let aidx = current_agent_index(m);
    if aidx < 0 { return 0; }
    count_calls_for_idx(m, aidx, tool_id)
}

fn agent_tool_call(
    m: const ToolAccessMap&,
    agent_id: const u8[:],
    tool_id: const u8[:],
    nth: i64,
) -> ToolCallRecord, bool {
    let aidx = find_agent_index(m, agent_id);
    if aidx < 0 || nth < 0 { return ToolCallRecord {}, false; }
    var seen: i64 = 0;
    var idx: i64 = 0;
    while idx < m.calls.len {
        if m.calls[idx].agent_idx == aidx && bytes_eq(m.calls[idx].tool_id, tool_id) {
            if seen == nth {
                return m.calls[idx].rec, true;
            }
            seen += 1;
        }
        idx += 1;
    }
    return ToolCallRecord {}, false;
}

fn select_agent(m: ToolAccessMap&, agent_id: const u8[:]) {
    if bytes_eq(m.active_agent_id, agent_id) { return; }
    let found = find_agent_index(m, agent_id);
    if found < 0 { return; }
    let aid_buf = buf32(agent_id);
    m.active_agent_id = aid_buf;
    m.has_open_tool = false;
    m.open_tool_id.resize(0);
    m.has_last_open_tool = false;
    m.last_open_tool_id.resize(0);
    m.has_selected_call = false;
    m.selected_call_id.resize(0);
    m.has_editor_seeded_key = false;
    m.editor_seeded_key.resize(0);
    m.has_edited_input = false;
    m.edited_input.resize(0);
    m.has_hovered_tool = false;
    m.hovered_tool_id.resize(0);
    push_event(m, ToolAccessMapEvent.AgentChanged { agent_id: aid_buf });
}

fn close_tool(m: ToolAccessMap&) {
    m.has_open_tool = false;
    m.open_tool_id.resize(0);
    push_event(m, ToolAccessMapEvent.ToolOpened { has_tool: false, tool_id: [] });
}

fn open_tool(m: ToolAccessMap&, tool_id: const u8[:], open: bool = true) {
    if !open || tool_id.len == 0 {
        close_tool(m);
        return;
    }
    let aidx = current_agent_index(m);
    if aidx < 0 { return; }
    if !agent_has_tool_idx(m, aidx, tool_id) {
        return;
    }
    let tid_buf = buf32(tool_id);
    m.has_last_open_tool = true;
    m.last_open_tool_id = tid_buf;

    // Select the LATEST call (`calls.last()`) for this tool (1:1 with tool_access_map.rs:732-735)
    let last_pi = last_call_pool_idx(m, aidx, tool_id);
    if last_pi >= 0 {
        m.has_selected_call = true;
        m.selected_call_id = m.calls[last_pi].rec.id;
    } else {
        m.has_selected_call = false;
        m.selected_call_id.resize(0);
    }
    m.has_editor_seeded_key = false;
    m.editor_seeded_key.resize(0);
    m.has_edited_input = false;
    m.edited_input.resize(0);
    m.has_hovered_tool = false;
    m.hovered_tool_id.resize(0);
    m.hovered_agent_hub = false;

    m.has_open_tool = true;
    m.open_tool_id = tid_buf;
    push_event(m, ToolAccessMapEvent.ToolOpened { has_tool: true, tool_id: tid_buf });
}

fn select_call(m: ToolAccessMap&, call_id: const u8[:]) {
    if m.has_selected_call && bytes_eq(m.selected_call_id, call_id) { return; }
    let cid_buf = buf32(call_id);
    m.has_selected_call = true;
    m.selected_call_id = cid_buf;
    m.has_editor_seeded_key = false;
    m.editor_seeded_key.resize(0);
    m.has_edited_input = false;
    m.edited_input.resize(0);
    if m.has_open_tool {
        push_event(m, ToolAccessMapEvent.CallSelected {
            tool_id: m.open_tool_id,
            call_id: cid_buf,
        });
    }
}

fn show_toast(m: ToolAccessMap&, msg: const u8[:]) {
    m.has_toast = true;
    m.toast_msg = buf96(msg);
    m.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };
}

fn replay_selected_call(
    m: ToolAccessMap&,
    override_input: const u8[:] = "",
    has_override: bool = false,
    reduced: bool = false,
    zh: bool = false,
) -> u8[..32], bool {
    if !m.has_open_tool { return [], false; }
    let aidx = current_agent_index(m);
    if aidx < 0 { return [], false; }
    let aid_buf = m.agents[aidx].id;
    let tid_buf = m.open_tool_id;
    if !agent_has_tool_idx(m, aidx, tid_buf) { return [], false; }

    var src_pi: i64 = -1;
    if m.has_selected_call {
        src_pi = find_call_pool_idx(m, aidx, tid_buf, m.selected_call_id);
    }
    if src_pi < 0 {
        src_pi = last_call_pool_idx(m, aidx, tid_buf);
    }

    let use_override = has_override || override_input.len > 0;
    let payload: u8[..256] = if use_override {
        buf256(override_input)
    } else if m.has_edited_input {
        m.edited_input
    } else if src_pi >= 0 {
        m.calls[src_pi].rec.input
    } else {
        buf256(DEFAULT_FALLBACK_INPUT)
    };

    let source_id: u8[..32] = if src_pi >= 0 {
        m.calls[src_pi].rec.id
    } else {
        buf32("manual")
    };

    m.replay_seq += 1;
    var new_id: u8[..32] = [];
    new_id.append("replay-");
    format(new_id, m.replay_seq);

    let is_reduced = reduced || kui::disabled_motion();
    let new_rec = if is_reduced {
        with_replay(
            call_done(new_id, payload, REDUCED_REPLAY_OUTPUT, "now", 310),
            true,
        )
    } else {
        with_replay(call_running(new_id, payload, "now"), true)
    };

    // Append persistently into call pool (evict oldest replay only if pool is full)
    if m.calls.len >= MAX_CALLS_POOL {
        var evict_i: i64 = -1;
        var scan: i64 = 0;
        while scan < m.calls.len {
            if m.calls[scan].rec.replay {
                evict_i = scan;
                break;
            }
            scan += 1;
        }
        if evict_i >= 0 {
            var sh = evict_i;
            while sh + 1 < m.calls.len {
                m.calls[sh] = m.calls[sh + 1];
                sh += 1;
            }
            m.calls.resize(m.calls.len - 1, CallEntry {});
        }
    }
    if m.calls.len < MAX_CALLS_POOL {
        let cl = m.calls.len;
        m.calls.resize(cl + 1, CallEntry {});
        m.calls[cl] = CallEntry {
            agent_idx: aidx,
            tool_id: tid_buf,
            rec: new_rec,
        };
    }

    m.has_selected_call = true;
    m.selected_call_id = new_id;
    m.has_editor_seeded_key = false;
    m.editor_seeded_key.resize(0);
    m.has_edited_input = false;
    m.edited_input.resize(0);

    if !is_reduced {
        m.has_pending_replay = true;
        m.pending_agent_id = aid_buf;
        m.pending_tool_id = tid_buf;
        m.pending_call_id = new_id;
        m.pending_started = kui_ui::now_secs();
    } else {
        m.has_pending_replay = false;
    }

    show_toast(m, tr_zh(zh, "Replayed tool call", "已重新执行该次工具调用"));
    push_event(m, ToolAccessMapEvent.Replayed {
        agent_id: aid_buf,
        tool_id: tid_buf,
        source_call_id: source_id,
        new_call_id: new_id,
        input: payload,
    });
    return new_id, true;
}

fn complete_pending_replay_if_ready(m: ToolAccessMap&, ui: kui_ui::Ui&, now: f64, rm: bool) {
    if !m.has_pending_replay { return; }
    if rm || (now - m.pending_started) >= REPLAY_DELAY_S {
        let aidx = find_agent_index(m, m.pending_agent_id);
        if aidx >= 0 {
            let pi = find_call_pool_idx(m, aidx, m.pending_tool_id, m.pending_call_id);
            if pi >= 0 {
                m.calls[pi].rec.status = AccessRunStatus.Done;
                m.calls[pi].rec.output = buf256(ASYNC_REPLAY_OUTPUT);
                m.calls[pi].rec.has_duration_ms = true;
                m.calls[pi].rec.duration_ms = 340;
            }
        }
        m.has_pending_replay = false;
    } else {
        ui.request_animation_frame();
    }
}

// --- Artwork & Vector Drawing Helpers (1:1 with tool_access_map.rs L30-153) ---

fn app_artwork_or_icon(
    ui: kui_ui::Ui&,
    name: const u8[:],
    side: f32,
    fallback: kui::ProIcon,
    fallback_side: f32,
    fg: kgpui::Hsla,
) -> kui_ui::El {
    let art = kui::pro_app_artwork(name);
    if art.len > 0 {
        return kui_ui::svg_el(ui, art, side, 24.0, fg);
    }
    let bm, has_bm = kui::infer_app_brand(name);
    if has_bm {
        return kui::brand_mark_el(ui, bm, side, fg);
    }
    kui::pro_icon(ui, fallback, fallback_side, fg)
}

fn tool_glyph(
    ui: kui_ui::Ui&,
    id: const u8[:],
    name: const u8[:],
    side: f32,
    fg: kgpui::Hsla,
) -> kui_ui::El {
    let art = kui::pro_app_artwork(name);
    if art.len > 0 {
        return kui_ui::svg_el(ui, art, side, 24.0, fg);
    }
    let bm, has_bm = kui::infer_app_brand(name);
    if has_bm {
        return kui::brand_mark_el(ui, bm, side, fg);
    }
    let ic = if eq_ascii_ci(id, "terminal") || eq_ascii_ci(id, "shell") {
        kui::ProIcon.Terminal
    } else if eq_ascii_ci(id, "database") || eq_ascii_ci(id, "db") || eq_ascii_ci(id, "sql") {
        kui::ProIcon.Database
    } else if eq_ascii_ci(id, "web") || eq_ascii_ci(id, "web-search") || eq_ascii_ci(id, "search") {
        kui::ProIcon.Globe
    } else if eq_ascii_ci(id, "code") {
        kui::ProIcon.Code
    } else if eq_ascii_ci(id, "mail") || eq_ascii_ci(id, "email") {
        kui::ProIcon.Mail
    } else {
        kui::ProIcon.Bolt
    };
    kui::pro_icon(ui, ic, side, fg)
}

fn drawer_tool_tile(
    ui: kui_ui::Ui&,
    tool: const AccessTool&,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let art = kui::pro_app_artwork(tool.name);
    let _, has_bm = kui::infer_app_brand(tool.name);
    if art.len > 0 || has_bm {
        return kui::pro_app_tile(ui, tool.name, 20.0);
    }
    kui_ui::div(ui)
        .size(20.0)
        .flex_none()
        .rounded(5.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .justify_center()
        .child(tool_glyph(ui, tool.id, tool.name, 12.0, p.ink))
}

fn spinning_ring_el(
    ui: kui_ui::Ui&,
    side: f32,
    stroke: f32,
    color: kgpui::Hsla,
    elapsed_s: f32,
    active: bool,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let c = side * 0.5;
    let r = (side - stroke) * 0.5;
    if r > 1.0 {
        pb.add_circle(c, c, r, 20);
        pb.stroke_into(dl, stroke, color.opacity(0.25), true);
        let angle: f32 = if active {
            (elapsed_s / 0.85) * TAU_F32
        } else {
            -FRAC_PI_2_F32
        };
        pb.reset();
        pb.add_arc(c, c, r, angle, angle + FRAC_PI_2_F32, 10);
        pb.stroke_into(dl, stroke, color, false);
    }
    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

fn paint_dashed_seg(
    dl: kui_ui::DrawList&,
    ax: f32,
    ay: f32,
    bx: f32,
    by: f32,
    color: kgpui::Hsla,
    stroke_w: f32,
) {
    let dx = bx - ax;
    let dy = by - ay;
    let dist = sqrt((dx * dx + dy * dy) as f64) as f32;
    if dist < 1.5 { return; }
    var pb = kui_ui::PathBuilder { .. };
    let step: f32 = 7.0;
    var d: f32 = 0.0;
    while d < dist {
        let t0 = d / dist;
        let t1 = min(1.0, (d + 3.2) / dist);
        if t1 > t0 {
            pb.reset();
            pb.move_to(kui_ui::point(ax + dx * t0, ay + dy * t0));
            pb.line_to(kui_ui::point(ax + dx * t1, ay + dy * t1));
            pb.stroke_into(dl, stroke_w, color, false);
        }
        d += step;
    }
}

fn paint_dashed_elbow(
    dl: kui_ui::DrawList&,
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    color: kgpui::Hsla,
    stroke_w: f32,
) {
    let xm = (x0 + x1) * 0.5;
    paint_dashed_seg(dl, x0, y0, xm, y0, color, stroke_w);
    paint_dashed_seg(dl, xm, y0, xm, y1, color, stroke_w);
    paint_dashed_seg(dl, xm, y1, x1, y1, color, stroke_w);
}

fn paint_joint(
    dl: kui_ui::DrawList&,
    px_c: f32,
    py_c: f32,
    stroke_col: kgpui::Hsla,
    card_bg: kgpui::Hsla,
) {
    var pb = kui_ui::PathBuilder { .. };
    pb.add_circle(px_c, py_c, 2.8, 16);
    pb.fill_into(dl, card_bg);
    pb.stroke_into(dl, 1.5, stroke_col, true);
}

// Exact 1:1 port of Rust `pro_connector_pulse` (`vertical_first = false`, rounded corners `r = 8.0`,
// trailing light comet flowing strictly along `p0 -> p1` = hub -> tool!).
fn paint_connector_pulse_h(
    dl: kui_ui::DrawList&,
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    radius: f32,
    base_color: kgpui::Hsla,
    pulse_color: kgpui::Hsla,
    has_pulse: bool,
    prog_in: f32,
    stroke_w: f32,
) {
    var pts: kgpui::Point[..64] = [];
    let xm = (x0 + x1) * 0.5;
    let dy = y1 - y0;
    let dx1 = xm - x0;
    let dx2 = x1 - xm;
    let r = max(0.0, min(radius, min(abs(dy) * 0.5, min(abs(dx1), abs(dx2)))));

    if r < 1.0 || abs(dy) < 1.0 {
        let steps: i64 = 40;
        pts.resize(steps + 1, kgpui::Point { x: 0.0, y: 0.0 });
        var si: i64 = 0;
        while si <= steps {
            let t: f32 = (si as f32) / steps;
            pts[si] = kui_ui::point(x0 + (x1 - x0) * t, y0 + dy * t);
            si += 1;
        }
    } else {
        let sy: f32 = if dy >= 0.0 { 1.0 } else { -1.0 };
        let sx1: f32 = if dx1 >= 0.0 { 1.0 } else { -1.0 };
        let sx2: f32 = if dx2 >= 0.0 { 1.0 } else { -1.0 };

        let bx = xm - sx1 * r;
        let by = y0;
        let c1x = xm;
        let c1y = y0;
        let dxp = xm;
        let dyp = y0 + sy * r;
        let ex = xm;
        let ey = y1 - sy * r;
        let c2x = xm;
        let c2y = y1;
        let fx = xm + sx2 * r;
        let fy = y1;

        pts.resize(29, kgpui::Point { x: 0.0, y: 0.0 });
        pts[0] = kui_ui::point(x0, y0);
        pts[1] = kui_ui::point(bx, by);
        var k1: i64 = 1;
        while k1 <= 8 {
            let u: f32 = k1 / 8.0;
            let inv = 1.0 - u;
            pts[1 + k1] = kui_ui::point(
                inv * inv * bx + 2.0 * inv * u * c1x + u * u * dxp,
                inv * inv * by + 2.0 * inv * u * c1y + u * u * dyp,
            );
            k1 += 1;
        }
        var k2: i64 = 1;
        while k2 <= 10 {
            let u: f32 = k2 / 10.0;
            pts[9 + k2] = kui_ui::point(xm, dyp + (ey - dyp) * u);
            k2 += 1;
        }
        var k3: i64 = 1;
        while k3 <= 8 {
            let u: f32 = k3 / 8.0;
            let inv = 1.0 - u;
            pts[19 + k3] = kui_ui::point(
                inv * inv * ex + 2.0 * inv * u * c2x + u * u * fx,
                inv * inv * ey + 2.0 * inv * u * c2y + u * u * fy,
            );
            k3 += 1;
        }
        pts[28] = kui_ui::point(x1, y1);
    }

    if pts.len < 2 { return; }

    var base_pb = kui_ui::PathBuilder { .. };
    base_pb.move_to(pts[0]);
    var pi: i64 = 1;
    while pi < pts.len {
        base_pb.line_to(pts[pi]);
        pi += 1;
    }
    base_pb.stroke_into(dl, stroke_w, base_color, false);

    if has_pulse {
        let prog = kui_ui::clamp01(prog_in);
        let total: f32 = pts.len - 1;
        let head = prog * total;
        let span = max(3.0, total * 0.24);
        var seg = kui_ui::PathBuilder { .. };
        var idx: i64 = 0;
        while idx + 1 < pts.len {
            let mid = (idx as f32) + 0.5;
            let dist = abs(mid - head);
            if dist <= span {
                let falloff = kui_ui::clamp01(1.0 - dist / span);
                let alpha = falloff * falloff;
                seg.reset();
                seg.move_to(pts[idx]);
                seg.line_to(pts[idx + 1]);
                seg.stroke_into(dl, stroke_w + 0.6 * alpha, pulse_color.opacity(alpha), false);
            }
            idx += 1;
        }
    }
}

// Compute the comet head point `(x, y)` along the hub -> tool horizontal elbow for testing/verification.
fn connector_pulse_point_h(
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    radius: f32,
    prog_in: f32,
) -> f32, f32 {
    let prog = kui_ui::clamp01(prog_in);
    let xm = (x0 + x1) * 0.5;
    let dy = y1 - y0;
    let dx1 = xm - x0;
    let dx2 = x1 - xm;
    let r = max(0.0, min(radius, min(abs(dy) * 0.5, min(abs(dx1), abs(dx2)))));
    if r < 1.0 || abs(dy) < 1.0 {
        return x0 + (x1 - x0) * prog, y0 + dy * prog;
    }
    if prog <= 0.33 {
        let t = prog / 0.33;
        return x0 + (xm - x0) * t, y0;
    }
    if prog <= 0.67 {
        let t = (prog - 0.33) / 0.34;
        return xm, y0 + dy * t;
    }
    let t = (prog - 0.67) / 0.33;
    return xm + (x1 - xm) * t, y1;
}

// --- Rolling Integer, Tactile Shell, & Compact Pro Button Helpers ---

fn tam_rolling_int_el(
    ui: kui_ui::Ui&,
    eid: u64,
    value: f64,
    suffix: const u8[:],
    size_px: f32,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let rounded = round(shown) as i64;
    var buf: u8[..48] = [];
    format(buf, rounded);
    if suffix.len > 0 { buf.append(suffix); }
    kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .text_color(color)
        .whitespace_nowrap()
}

struct TactileSpec {
    eid: u64 = 0,
    aria: const u8[:] = "",
    role: kgpui::Role = kgpui::Role.Button,
    radius: f32 = 9.0,
    rest_bg: kgpui::Hsla = kgpui::Hsla { .. },
    hover_bg: kgpui::Hsla = kgpui::Hsla { .. },
    rest_border: kgpui::Hsla = kgpui::Hsla { .. },
    hover_border: kgpui::Hsla = kgpui::Hsla { .. },
    selected_flag: bool = false,
    has_fixed_w: bool = false,
    fixed_w: f32 = 0.0,
    has_fixed_h: bool = false,
    fixed_h: f32 = 0.0,
    full_w: bool = false,
    with_shadow_xs: bool = false,
}

fn render_tactile_shell(
    ui: kui_ui::Ui&,
    spec: TactileSpec,
    inner: kui_ui::El,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(spec.eid, "tact-hov"), ui.is_hovered(spec.eid));
    let down = kui::pro_snappy(ui, eid_key(spec.eid, "tact-prs"), ui.control_pressed(spec.eid));
    let face_bg = kui::pro_mix_color(spec.rest_bg, spec.hover_bg, hov);
    let face_bdr = kui::pro_mix_color(spec.rest_border, spec.hover_border, hov);

    let b = ui.bounds_of(spec.eid);
    let bw = if b.size.width > 1.0 { b.size.width } else if spec.has_fixed_w { spec.fixed_w } else { 120.0 };
    let bh = if b.size.height > 1.0 { b.size.height } else if spec.has_fixed_h { spec.fixed_h } else { 32.0 };
    let ix = clamp(bw * 0.018 * down, 0.0, 2.0);
    let iy = clamp(bh * 0.036 * down, 0.0, 1.2);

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
    if face_bdr.a > 0.001 {
        face = face.border_1().border_color(face_bdr);
    }

    var btn = kui_ui::div(ui)
        .id_u64(spec.eid)
        .role(spec.role)
        .aria_label(spec.aria)
        .tab_index(0)
        .relative()
        .rounded(spec.radius)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(face)
        .child(inner.relative().top(0.5 * down));

    if spec.has_fixed_w {
        btn = btn.w(spec.fixed_w).flex_none();
    } else if spec.full_w {
        btn = btn.w_full();
    } else {
        btn = btn.flex_none();
    }
    if spec.has_fixed_h {
        btn = btn.h(spec.fixed_h);
    }
    if spec.selected_flag {
        btn = btn.selected(true);
    }
    if spec.with_shadow_xs {
        btn = btn.shadow(tam_shadow_xs());
    }
    btn
}

fn render_compact_pro_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    has_icon: bool,
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "tact-hov"), ui.is_hovered(eid));
    let rest_bg = match style_kind {
        Primary => p.primary,
        Secondary => p.card,
        Ghost => kgpui::transparent_black(),
        Danger => p.red_soft,
        Subtle => p.subtle,
    };
    let hover_bg = match style_kind {
        Primary => kui::pro_mix_color(p.primary, p.on_primary, 0.12),
        Secondary => p.chip_hover,
        Ghost => p.hover,
        Danger => p.red.opacity(0.22),
        Subtle => p.hover,
    };
    let fg_base = match style_kind {
        Primary => p.on_primary,
        Danger => p.red_ink,
        Ghost => p.text,
        _ => p.ink,
    };
    let fg = if style_kind == kui::ProBtnStyle.Ghost {
        kui::pro_mix_color(fg_base, p.ink, hov * 0.85)
    } else {
        fg_base
    };
    let bdr = match style_kind {
        Primary => kgpui::transparent_black(),
        Ghost => kgpui::transparent_black(),
        Danger => p.red.opacity(0.28),
        _ => p.line_strong,
    };

    var inner = kui_ui::div(ui)
        .h(28.0)
        .px_pad(9.0)
        .flex_row()
        .items_center()
        .justify_center()
        .gap(5.0);
    if has_icon {
        inner = inner.child(kui::pro_icon(ui, icon, 13.0, fg));
    }
    inner = inner.child(
        kui_ui::text_el(ui, label)
            .text_size(12.5)
            .font_medium()
            .text_color(fg)
            .whitespace_nowrap()
    );

    render_tactile_shell(
        ui,
        TactileSpec {
            eid: eid,
            aria: label,
            radius: 7.0,
            rest_bg: rest_bg,
            hover_bg: hover_bg,
            rest_border: bdr,
            hover_border: bdr,
            ..
        },
        inner,
        p,
    )
}

fn render_compact_icon_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    icon: kui::ProIcon,
    side: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .size(side)
        .flex_none()
        .rounded(7.0)
        .hover_bg(p.hover)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(kui::pro_icon(ui, icon, max(13.0, side * 0.52), p.muted))
}

// --- Editor Seeding & Focus Helpers ---

fn resolve_drawer_selection(
    m: const ToolAccessMap&,
    aidx: i64,
    tid: const u8[:],
) -> i64 {
    if m.has_selected_call {
        let found = find_call_pool_idx(m, aidx, tid, m.selected_call_id);
        if found >= 0 { return found; }
    }
    last_call_pool_idx(m, aidx, tid)
}

fn build_seed_key(
    aid: const u8[:],
    tid: const u8[:],
    cid: const u8[:],
    has_cid: bool,
) -> u8[..128] {
    var key: u8[..128] = [];
    let n1 = utf8_clip(aid, 36);
    if n1 > 0 { key.append(aid[0..n1]); }
    key.push(':');
    let n2 = utf8_clip(tid, 36);
    if n2 > 0 { key.append(tid[0..n2]); }
    key.push(':');
    if has_cid && cid.len > 0 {
        let n3 = utf8_clip(cid, 44);
        if n3 > 0 { key.append(cid[0..n3]); }
    } else {
        key.append("empty");
    }
    key
}

fn ensure_input_editor_seeded(m: ToolAccessMap&, base: u64, aidx: i64, tid: const u8[:], zh: bool) -> u8[..256], u8[..128], i64 {
    let sel_pi = resolve_drawer_selection(m, aidx, tid);
    let seed_key = if sel_pi >= 0 {
        build_seed_key(m.agents[aidx].id, tid, m.calls[sel_pi].rec.id, true)
    } else {
        build_seed_key(m.agents[aidx].id, tid, "", false)
    };
    let seed_input = if sel_pi >= 0 {
        m.calls[sel_pi].rec.input
    } else {
        buf256(DEFAULT_FALLBACK_INPUT)
    };

    m.input_editor.id = input_editor_eid(base);
    m.input_editor.mode = kui::InputMode.Multi;
    m.input_editor.placeholder = tr_zh(zh, "JSON or command input…", "输入调用载荷…");

    if !m.has_editor_seeded_key || !bytes_eq(m.editor_seeded_key, seed_key) {
        kui::set_text(m.input_editor, seed_input);
        m.has_editor_seeded_key = true;
        m.editor_seeded_key = seed_key;
        m.has_edited_input = false;
        m.edited_input.resize(0);
    }
    return seed_input, seed_key, sel_pi;
}

fn is_tam_focused(ui: const kui_ui::Ui&, base: u64, m: const ToolAccessMap&) -> bool {
    let foc = ui.focused_eid;
    if foc == 0 { return true; }
    if foc == base
        || foc == agent_tabs_eid(base)
        || foc == hub_agent_card_eid(base)
        || foc == calls_drawer_eid(base)
        || foc == calls_list_eid(base)
        || foc == drawer_back_eid(base)
        || foc == input_editor_eid(base)
        || foc == input_wrap_eid(base)
        || foc == reset_in_eid(base)
        || foc == replay_btn_eid(base)
        || foc == out_scroll_eid(base)
        || foc == restore_tam_eid(base)
    {
        return true;
    }
    var ai: i64 = 0;
    while ai < m.agents.len {
        if foc == atab_eid(base, m.agents[ai].id) { return true; }
        ai += 1;
    }
    var ti: i64 = 0;
    while ti < m.tools.len {
        if foc == tmap_tool_eid(base, m.tools[ti].id) { return true; }
        ti += 1;
    }
    var ci: i64 = 0;
    while ci < m.calls.len {
        if foc == crow_eid(base, m.calls[ci].rec.id) { return true; }
        ci += 1;
    }
    false
}

// --- Input, Click, Hover, & Keyboard Handling ---

fn process_interactions(
    m: ToolAccessMap&,
    ui: kui_ui::Ui&,
    base: u64,
    aidx: i64,
    rm: bool,
    zh: bool,
) {
    // 1. Seed editor before processing input if drawer is open
    var orig_input: u8[..256] = buf256(DEFAULT_FALLBACK_INPUT);
    if m.has_open_tool {
        let si, _, _ = ensure_input_editor_seeded(m, base, aidx, m.open_tool_id, zh);
        orig_input = si;
    }

    // 2. Clicking editor wrapper focuses the real `kui::Editor`
    if m.has_open_tool && (ui.was_clicked(input_wrap_eid(base)) || ui.was_clicked(input_editor_eid(base))) {
        ui.set_focus(m.input_editor.id, false);
    }

    // 3. Scan keyboard events
    var has_escape = false;
    var has_left = false;
    var has_right = false;
    var has_cmd_return = false;
    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kn = ui.event_key_name(ev);
            if key_is_escape(kn) {
                has_escape = true;
            } else if key_is_left(kn) {
                has_left = true;
            } else if key_is_right(kn) {
                has_right = true;
            } else if (ev.ctrl || ev.meta) && key_is_return(kn) {
                has_cmd_return = true;
            }
        }
        ev_i += 1;
    }

    // 4. Real `kui::Editor` text input & Cmd/Ctrl+Return shortcut when drawer is open
    let ed_focused = m.has_open_tool && ui.is_focused(m.input_editor.id);
    var consumed_escape = false;
    var consumed_cmd_return = false;
    if ed_focused {
        let ed_ev = kui::edit_input(m.input_editor, ui, false, true);
        if ed_ev == kui::EditEvent.Changed {
            m.has_edited_input = true;
            m.edited_input = buf256(kui::text_value(m.input_editor));
        } else if ed_ev == kui::EditEvent.Submitted {
            let cur = buf256(kui::text_value(m.input_editor));
            m.replay_selected_call(cur, true, rm, zh);
            consumed_cmd_return = true;
        } else if ed_ev == kui::EditEvent.Cancelled {
            m.close_tool();
            ui.set_focus(base, true);
            consumed_escape = true;
        }
        if has_cmd_return && !consumed_cmd_return {
            let cur = buf256(kui::text_value(m.input_editor));
            m.replay_selected_call(cur, true, rm, zh);
            consumed_cmd_return = true;
        }
    }

    // 5. Component-level keyboard shortcuts (1:1 with tool_access_map.rs L2247-2279)
    let tam_focused = is_tam_focused(ui, base, m);
    if has_escape && !consumed_escape && m.has_open_tool && tam_focused {
        m.close_tool();
        ui.set_focus(base, true);
    } else if has_cmd_return && !consumed_cmd_return && m.has_open_tool && tam_focused {
        let cur = buf256(kui::text_value(m.input_editor));
        m.replay_selected_call(cur, true, rm, zh);
    } else if !m.has_open_tool && !ed_focused && tam_focused && m.agents.len > 0 {
        if has_left {
            let next_i = (aidx + m.agents.len - 1) % m.agents.len;
            let nid = m.agents[next_i].id;
            m.select_agent(nid);
        } else if has_right {
            let next_i = (aidx + 1) % m.agents.len;
            let nid = m.agents[next_i].id;
            m.select_agent(nid);
        }
    }

    // 6. Agent tab clicks
    var ai: i64 = 0;
    while ai < m.agents.len {
        let aid = m.agents[ai].id;
        if ui.was_clicked(atab_eid(base, aid)) {
            m.select_agent(aid);
            break;
        }
        ai += 1;
    }

    // 7. Map tool clicks vs Drawer button & call row clicks
    if !m.has_open_tool {
        var ti: i64 = 0;
        while ti < m.tools.len {
            let tid = m.tools[ti].id;
            if ui.was_clicked(tmap_tool_eid(base, tid)) {
                m.open_tool(tid, true);
                break;
            }
            ti += 1;
        }
    } else {
        if ui.was_clicked(drawer_back_eid(base)) {
            m.close_tool();
            ui.set_focus(base, true);
        } else if ui.was_clicked(reset_in_eid(base)) {
            kui::set_text(m.input_editor, orig_input);
            m.has_edited_input = false;
            m.edited_input.resize(0);
        } else if ui.was_clicked(replay_btn_eid(base)) {
            let cur = buf256(kui::text_value(m.input_editor));
            m.replay_selected_call(cur, true, rm, zh);
        } else {
            let cur_aidx = current_agent_index(m);
            var ci: i64 = 0;
            while ci < m.calls.len {
                if m.calls[ci].agent_idx == cur_aidx && bytes_eq(m.calls[ci].tool_id, m.open_tool_id) {
                    let cid = m.calls[ci].rec.id;
                    if ui.was_clicked(crow_eid(base, cid)) {
                        m.select_call(cid);
                        break;
                    }
                }
                ci += 1;
            }
        }
    }

    // 8. Hover spotlight tracking (only when map is visible)
    if !m.has_open_tool {
        m.hovered_agent_hub = ui.is_hovered(hub_agent_card_eid(base));
        let cur_aidx = current_agent_index(m);
        var found_hov = false;
        var ti: i64 = 0;
        while ti < m.tools.len {
            let tid = m.tools[ti].id;
            if agent_has_tool_idx(m, cur_aidx, tid) && ui.is_hovered(tmap_tool_eid(base, tid)) {
                m.has_hovered_tool = true;
                m.hovered_tool_id = tid;
                found_hov = true;
                break;
            }
            ti += 1;
        }
        if !found_hov {
            m.has_hovered_tool = false;
            m.hovered_tool_id.resize(0);
        }
    } else {
        m.hovered_agent_hub = false;
        m.has_hovered_tool = false;
        m.hovered_tool_id.resize(0);
    }
}

// --- Sub-Renderers: Loading, Empty, Header, Tabs, Hub, Tool Card, Wires, Drawer ---

fn build_loading_skeleton(
    ui: kui_ui::Ui&,
    base: u64,
    stage_w: f32,
    elapsed_s: f32,
) -> kui_ui::El {
    let phase = elapsed_s * 0.9;
    let inner = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(MAX_MAP_W)
        .flex_col()
        .gap(14.0)
        .child(kui::pro_skeleton_bar_shimmer(ui, min(220.0, stage_w), 18.0, 6.0, phase))
        .child(kui::pro_skeleton_bar_shimmer(ui, min(320.0, stage_w), 28.0, 7.0, phase + 0.1))
        .child(kui::pro_skeleton_bar_shimmer(ui, min(660.0, stage_w), 280.0, 10.0, phase + 0.2).w_full());
    kui_ui::div(ui).w_full().flex_col().items_center().child(inner)
}

fn build_empty_state(
    ui: kui_ui::Ui&,
    base: u64,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    let inner = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(MAX_MAP_W)
        .rounded(12.0)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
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
                .child(kui::pro_icon(ui, kui::ProIcon.Shield, 18.0, p.muted))
        )
        .child(
            kui_ui::text_el(
                ui,
                tr_zh(zh, "No agents or tools configured", "暂无智能体或工具映射"),
            )
            .text_size(14.0)
            .font_medium()
            .text_color(p.ink)
        )
        .child(
            kui_ui::text_el(
                ui,
                tr_zh(
                    zh,
                    "Provide run agents and tools to inspect granted permissions and replay calls.",
                    "传入运行代理与工具清单即可查看权限状态并逐条重放调用。",
                ),
            )
            .max_w(320.0)
            .text_size(13.0)
            .line_height(19.0)
            .text_color(p.muted)
            .text_center()
        )
        .child(
            kui_ui::div(ui)
                .pt(4.0)
                .child(render_compact_pro_btn(
                    ui,
                    restore_tam_eid(base),
                    tr_zh(zh, "Load sample map", "加载示例图谱"),
                    false,
                    kui::ProIcon.Shield,
                    kui::ProBtnStyle.Secondary,
                    p,
                ))
        );
    kui_ui::div(ui).w_full().flex_col().items_center().child(inner)
}

fn build_tool_card(
    ui: kui_ui::Ui&,
    m: const ToolAccessMap&,
    base: u64,
    aidx: i64,
    tool: const AccessTool&,
    has_card_w: bool,
    card_w: f32,
    t_vis: f32,
    elapsed_s: f32,
    rm: bool,
    zh: bool,
    card_bg: kgpui::Hsla,
    brand_bg: kgpui::Hsla,
    brand_fg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El, ToolStand {
    let stand, call_n, has_last_dur, last_dur = classify_tool_for_agent(m, aidx, tool.id);
    let blocked = stand == ToolStand.NoAccess;
    let tname = localize_str(tool.name, zh);

    let meta_el = match stand {
        ActiveNow => kui_ui::div(ui)
            .h(16.0)
            .px_pad(5.0)
            .rounded(4.0)
            .bg(brand_bg)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(4.0)
            .child(spinning_ring_el(ui, 8.5, 1.4, brand_fg, elapsed_s, !rm))
            .child(
                kui_ui::text_el(ui, tr_zh(zh, "Running", "调用中"))
                    .text_size(10.5)
                    .font_medium()
                    .text_color(brand_fg)
                    .whitespace_nowrap()
            ),
        Failed => kui_ui::div(ui)
            .h(16.0)
            .px_pad(5.0)
            .rounded(4.0)
            .bg(p.red_soft)
            .flex_none()
            .flex_row()
            .items_center()
            .child(
                kui_ui::text_el(ui, tr_zh(zh, "Failed", "失败"))
                    .text_size(10.5)
                    .font_medium()
                    .text_color(p.red_ink)
                    .whitespace_nowrap()
            ),
        Used => {
            var dur_txt: u8[..48] = [];
            if has_last_dur {
                dur_txt.append(tr_zh(zh, "Last call", "最近"));
                dur_txt.push(' ');
                dur_txt.append(format_duration(last_dur));
            } else {
                dur_txt.append(tr_zh(zh, "Used", "已使用"));
            }
            kui_ui::text_el(ui, dur_txt)
                .flex_1()
                .min_w_0()
                .truncate()
                .text_size(11.0)
                .text_color(p.muted)
        },
        Idle => kui_ui::text_el(ui, tr_zh(zh, "Not used yet", "尚未使用"))
            .text_size(11.0)
            .text_color(p.muted)
            .whitespace_nowrap(),
        NoAccess => kui_ui::text_el(ui, tr_zh(zh, "No access", "无访问权限"))
            .text_size(11.0)
            .text_color(p.muted)
            .whitespace_nowrap(),
    };

    let bdr_col = match stand {
        ActiveNow => brand_fg.opacity(0.55),
        Failed => p.red.opacity(0.45),
        _ => p.line,
    };

    var top_row = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .gap(6.0)
        .min_w_0()
        .child(
            kui_ui::div(ui)
                .size(16.0)
                .flex_none()
                .rounded(4.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .justify_center()
                .child(tool_glyph(ui, tool.id, tool.name, 10.0, p.text))
        )
        .child(
            kui_ui::text_el(ui, tname)
                .flex_1()
                .min_w_0()
                .truncate()
                .text_size(12.0)
                .line_height(16.0)
                .font_medium()
                .text_color(p.ink)
        );
    if call_n > 0 {
        var cnt_buf: u8[..24] = [];
        format(cnt_buf, call_n);
        cnt_buf.append(" ×");
        top_row = top_row.child(
            kui_ui::text_el(ui, cnt_buf)
                .flex_none()
                .text_size(11.0)
                .text_color(p.muted)
                .whitespace_nowrap()
        );
    }

    var inner = kui_ui::div(ui)
        .h(TOOL_CARD_H)
        .pl(8.0)
        .pr(10.0)
        .flex_col()
        .justify_center()
        .gap(2.0)
        .child(top_row)
        .child(
            kui_ui::div(ui)
                .w_full()
                .h(16.0)
                .pl(22.0)
                .flex_row()
                .items_center()
                .min_w_0()
                .child(meta_el)
        );
    if has_card_w {
        inner = inner.w(card_w);
    } else {
        inner = inner.w_full();
    }

    if blocked {
        var aria_blk: u8[..96] = [];
        let tn_n = utf8_clip(tname, 60);
        if tn_n > 0 { aria_blk.append(tname[0..tn_n]); }
        aria_blk.append(", ");
        aria_blk.append(tr_zh(zh, "no access", "无访问权限"));

        var blk_el = kui_ui::div(ui)
            .id_u64(tmap_tool_eid(base, tool.id))
            .role(kgpui::Role.Status)
            .aria_label(aria_blk)
            .h(TOOL_CARD_H)
            .rounded(9.0)
            .border_1()
            .border_color(bdr_col)
            .opacity(t_vis)
            .child(inner);
        if has_card_w {
            blk_el = blk_el.w(card_w);
        } else {
            blk_el = blk_el.w_full();
        }
        return blk_el, stand;
    }

    var aria_ok: u8[..96] = [];
    let tn_n2 = utf8_clip(tname, 60);
    if tn_n2 > 0 { aria_ok.append(tname[0..tn_n2]); }
    aria_ok.append(", ");
    format(aria_ok, call_n);
    aria_ok.append(if call_n == 1 { " call" } else { " calls" });

    let is_tool_sel = m.has_open_tool && bytes_eq(m.open_tool_id, tool.id);
    let hov_bg = kui::pro_mix_color(card_bg, brand_fg, if p.dark { 0.06 } else { 0.03 });
    let btn = render_tactile_shell(
        ui,
        TactileSpec {
            eid: tmap_tool_eid(base, tool.id),
            aria: aria_ok,
            role: kgpui::Role.Button,
            radius: 9.0,
            rest_bg: card_bg,
            hover_bg: hov_bg,
            rest_border: bdr_col,
            hover_border: p.line_strong,
            selected_flag: is_tool_sel,
            has_fixed_w: has_card_w,
            fixed_w: card_w,
            has_fixed_h: true,
            fixed_h: TOOL_CARD_H,
            full_w: !has_card_w,
            with_shadow_xs: !p.dark,
        },
        inner,
        p,
    )
    .opacity(t_vis);

    return btn, stand;
}

fn build_wires_canvas(
    ui: kui_ui::Ui&,
    base: u64,
    eff_w: f32,
    map_h: f32,
    agent_x: f32,
    agent_w: f32,
    cy_mid: f32,
    tool_w: f32,
    left_specs: const WireSpec[:],
    right_specs: const WireSpec[:],
    has_pulse: bool,
    pulse_t: f32,
    wire_used: kgpui::Hsla,
    wire_glint: kgpui::Hsla,
    wire_off: kgpui::Hsla,
    red_wire: kgpui::Hsla,
    card_bg: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let port_lx = agent_x;
    let port_rx = agent_x + agent_w;

    var any_left_on = false;
    var li: i64 = 0;
    while li < left_specs.len {
        let sp = left_specs[li];
        let p_tool_x = sp.tx + tool_w;
        let p_tool_y = sp.ty + TOOL_CARD_HALF_H;
        match sp.stand {
            NoAccess => {
                paint_dashed_elbow(dl, port_lx, cy_mid, p_tool_x, p_tool_y, wire_off.opacity(sp.vis), 1.5);
            },
            Failed => {
                any_left_on = true;
                paint_connector_pulse_h(
                    dl,
                    port_lx,
                    cy_mid,
                    p_tool_x,
                    p_tool_y,
                    8.0,
                    red_wire.opacity((0.68 + 0.25 * sp.spt) * sp.vis),
                    red_wire.opacity(sp.vis),
                    has_pulse && sp.spt > 0.5,
                    pulse_t,
                    1.5 + 0.35 * sp.spt,
                );
            },
            ActiveNow => {
                any_left_on = true;
                paint_connector_pulse_h(
                    dl,
                    port_lx,
                    cy_mid,
                    p_tool_x,
                    p_tool_y,
                    8.0,
                    wire_used.opacity(sp.vis),
                    wire_glint.opacity(sp.vis),
                    has_pulse,
                    pulse_t,
                    1.6 + 0.35 * sp.spt,
                );
            },
            _ => {
                any_left_on = true;
                paint_connector_pulse_h(
                    dl,
                    port_lx,
                    cy_mid,
                    p_tool_x,
                    p_tool_y,
                    8.0,
                    wire_used.opacity(sp.vis),
                    wire_glint.opacity(sp.vis),
                    has_pulse && sp.spt > 0.5,
                    pulse_t,
                    1.5 + 0.35 * sp.spt,
                );
            },
        }
        li += 1;
    }

    var any_right_on = false;
    var ri: i64 = 0;
    while ri < right_specs.len {
        let sp = right_specs[ri];
        let p_tool_x = sp.tx;
        let p_tool_y = sp.ty + TOOL_CARD_HALF_H;
        match sp.stand {
            NoAccess => {
                paint_dashed_elbow(dl, port_rx, cy_mid, p_tool_x, p_tool_y, wire_off.opacity(sp.vis), 1.5);
            },
            Failed => {
                any_right_on = true;
                paint_connector_pulse_h(
                    dl,
                    port_rx,
                    cy_mid,
                    p_tool_x,
                    p_tool_y,
                    8.0,
                    red_wire.opacity((0.68 + 0.25 * sp.spt) * sp.vis),
                    red_wire.opacity(sp.vis),
                    has_pulse && sp.spt > 0.5,
                    pulse_t,
                    1.5 + 0.35 * sp.spt,
                );
            },
            ActiveNow => {
                any_right_on = true;
                paint_connector_pulse_h(
                    dl,
                    port_rx,
                    cy_mid,
                    p_tool_x,
                    p_tool_y,
                    8.0,
                    wire_used.opacity(sp.vis),
                    wire_glint.opacity(sp.vis),
                    has_pulse,
                    pulse_t,
                    1.6 + 0.35 * sp.spt,
                );
            },
            _ => {
                any_right_on = true;
                paint_connector_pulse_h(
                    dl,
                    port_rx,
                    cy_mid,
                    p_tool_x,
                    p_tool_y,
                    8.0,
                    wire_used.opacity(sp.vis),
                    wire_glint.opacity(sp.vis),
                    has_pulse && sp.spt > 0.5,
                    pulse_t,
                    1.5 + 0.35 * sp.spt,
                );
            },
        }
        ri += 1;
    }

    paint_joint(dl, port_lx, cy_mid, if any_left_on { wire_used } else { wire_off }, card_bg);
    paint_joint(dl, port_rx, cy_mid, if any_right_on { wire_used } else { wire_off }, card_bg);

    kui_ui::canvas_el(ui, eff_w, map_h, dl.vertices)
        .id_u64(wires_canvas_eid(base))
        .absolute()
        .left(0.0)
        .top(0.0)
}

fn build_drawer_panel(
    ui: kui_ui::Ui&,
    m: ToolAccessMap&,
    base: u64,
    aidx: i64,
    tid: const u8[:],
    interactive: bool,
    narrow: bool,
    elapsed_s: f32,
    rm: bool,
    zh: bool,
    card_bg: kgpui::Hsla,
    well_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    brand_bg: kgpui::Hsla,
    brand_fg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El, bool {
    let tidx = find_tool_index(m, tid);
    if tidx < 0 || !agent_has_tool_idx(m, aidx, tid) {
        return kui_ui::div(ui), false;
    }
    let tool_def = m.tools[tidx];
    let orig_input, seed_key, sel_pi = ensure_input_editor_seeded(m, base, aidx, tid, zh);

    let has_sel = sel_pi >= 0;
    let sel_rec = if has_sel { m.calls[sel_pi].rec } else { ToolCallRecord {} };

    let cur_ed_val = kui::text_value(m.input_editor);
    let is_dirty = m.has_edited_input && !bytes_eq(cur_ed_val, orig_input);

    // Build scrollable call list
    var call_list = kui_ui::div(ui)
        .w_full()
        .max_h(if narrow { 112.0 } else { 228.0 })
        .overflow_y_scroll()
        .p(2.0)
        .flex_col()
        .gap(2.0);
    if interactive {
        call_list = call_list.id_u64(calls_list_eid(base)).role(kgpui::Role.ListBox);
    }

    var call_count: i64 = 0;
    var ci: i64 = 0;
    while ci < m.calls.len {
        if m.calls[ci].agent_idx == aidx && bytes_eq(m.calls[ci].tool_id, tid) {
            call_count += 1;
            let rec = m.calls[ci].rec;
            let active = has_sel && bytes_eq(sel_rec.id, rec.id);
            let status_ic = match rec.status {
                Running => spinning_ring_el(ui, 11.0, 1.5, brand_fg, elapsed_s, !rm),
                Failed => kui::pro_icon(ui, kui::ProIcon.AlertTriangle, 13.0, p.red_ink),
                _ => kui::pro_check_draw(ui, crow_chk_eid(base, rec.id), true, 13.0, false, p.green_ink),
            };
            let compact_in = compact_input_line(rec.input);
            let time_lbl = if rec.has_duration_ms {
                format_duration(rec.duration_ms)
            } else {
                buf16(rec.at)
            };

            var row_inner = kui_ui::div(ui)
                .w_full()
                .h(30.0)
                .pl(6.0)
                .pr(8.0)
                .flex_row()
                .items_center()
                .gap(7.0)
                .child(status_ic)
                .child(
                    kui_ui::text_el(ui, compact_in)
                        .flex_1()
                        .min_w_0()
                        .truncate()
                        .font_mono()
                        .text_size(11.5)
                        .text_color(p.ink)
                );
            if rec.replay {
                row_inner = row_inner.child(
                    kui_ui::div(ui)
                        .h(16.0)
                        .px_pad(5.0)
                        .rounded(4.0)
                        .bg(brand_bg)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .child(
                            kui_ui::text_el(ui, tr_zh(zh, "Replay", "重放"))
                                .text_size(10.5)
                                .font_medium()
                                .text_color(brand_fg)
                                .whitespace_nowrap()
                        )
                );
            }
            row_inner = row_inner.child(
                kui_ui::text_el(ui, time_lbl)
                    .flex_none()
                    .text_size(11.0)
                    .text_color(p.muted)
                    .whitespace_nowrap()
            );

            if interactive {
                call_list = call_list.child(render_tactile_shell(
                    ui,
                    TactileSpec {
                        eid: crow_eid(base, rec.id),
                        aria: compact_in,
                        role: kgpui::Role.ListBoxOption,
                        radius: 7.0,
                        rest_bg: if active { fill_bg } else { kgpui::transparent_black() },
                        hover_bg: if active { fill_bg } else { well_bg },
                        rest_border: kgpui::transparent_black(),
                        hover_border: kgpui::transparent_black(),
                        selected_flag: active,
                        full_w: true,
                        ..
                    },
                    row_inner,
                    p,
                ));
            } else {
                call_list = call_list.child(
                    kui_ui::div(ui)
                        .w_full()
                        .rounded(7.0)
                        .bg(if active { fill_bg } else { kgpui::transparent_black() })
                        .child(row_inner)
                );
            }
        }
        ci += 1;
    }

    if call_count == 0 {
        call_list = call_list.child(
            kui_ui::div(ui)
                .py_pad(18.0)
                .px_pad(8.0)
                .child(
                    kui_ui::text_el(
                        ui,
                        tr_zh(
                            zh,
                            "Not called yet — enter an input on the right and press Replay.",
                            "尚未产生调用——可在右侧输入参数后点击“重放”直接试运行。",
                        ),
                    )
                    .text_size(12.0)
                    .text_color(p.muted)
                )
        );
    }

    // Output / Error viewer
    let is_failed = has_sel && sel_rec.status == AccessRunStatus.Failed;
    let is_running = has_sel && sel_rec.status == AccessRunStatus.Running;
    let out_header = if is_failed {
        tr_zh(zh, "ERROR", "错误输出")
    } else {
        tr_zh(zh, "OUTPUT", "返回结果")
    };

    let out_box = if has_sel {
        if is_running {
            kui_ui::div(ui)
                .w_full()
                .px_pad(10.0)
                .py_pad(8.0)
                .rounded(7.0)
                .bg(well_bg)
                .border_1()
                .border_color(p.line)
                .child(kui::pro_shimmer_text(
                    ui,
                    wait_out_eid(base),
                    tr_zh(zh, "Waiting for tool response…", "正在等待工具响应…"),
                    p.muted,
                    p.ink,
                    12.0,
                    17.0,
                ))
        } else {
            kui_ui::div(ui)
                .id_u64(out_scroll_eid(base))
                .w_full()
                .max_h(78.0)
                .overflow_y_scroll()
                .px_pad(10.0)
                .py_pad(8.0)
                .rounded(7.0)
                .bg(well_bg)
                .border_1()
                .border_color(if is_failed { p.red.opacity(0.35) } else { p.line })
                .child(
                    kui_ui::text_el(ui, sel_rec.output)
                        .w_full()
                        .font_mono()
                        .text_size(11.5)
                        .line_height(17.0)
                        .text_color(if is_failed { p.red_ink } else { p.ink })
                )
        }
    } else {
        kui_ui::div(ui)
            .w_full()
            .px_pad(10.0)
            .py_pad(8.0)
            .rounded(7.0)
            .bg(well_bg)
            .border_1()
            .border_color(p.line)
            .child(
                kui_ui::text_el(ui, tr_zh(zh, "No output yet", "暂无输出"))
                    .text_size(12.0)
                    .text_color(p.muted)
            )
    };

    // Real multiline `kui::Editor` wrapped in monospace container
    let ed_focused = interactive && ui.is_focused(m.input_editor.id);
    let ph = tr_zh(zh, "JSON or command input…", "输入调用载荷…");
    let ed_el = if interactive {
        kui::input_multi(
            ui,
            m.input_editor,
            ph,
            11.5,
            16.5,
            58.0,
            58.0,
            p.ink,
            p.faint,
            p.accent_soft,
        )
    } else {
        kui_ui::text_el(ui, cur_ed_val)
            .w_full()
            .text_size(11.5)
            .line_height(16.5)
            .text_color(p.ink)
    };

    var input_hdr = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .justify_between()
        .child(
            kui_ui::text_el(ui, tr_zh(zh, "INPUT (EDITABLE)", "输入参数（可编辑）"))
                .text_size(10.5)
                .font_medium()
                .text_color(p.muted)
        );
    if has_sel {
        var at_buf: u8[..24] = [];
        at_buf.append("@ ");
        at_buf.append(sel_rec.at);
        input_hdr = input_hdr.child(
            kui_ui::text_el(ui, at_buf)
                .text_size(11.0)
                .text_color(p.faint)
                .whitespace_nowrap()
        );
    }

    var action_row = kui_ui::div(ui)
        .w_full()
        .pt(2.0)
        .flex_row()
        .items_center()
        .justify_end()
        .gap(6.0);
    if interactive {
        if is_dirty {
            action_row = action_row.child(render_compact_pro_btn(
                ui,
                reset_in_eid(base),
                tr_zh(zh, "Reset", "重置"),
                true,
                kui::ProIcon.Undo,
                kui::ProBtnStyle.Ghost,
                p,
            ));
        }
        action_row = action_row.child(render_compact_pro_btn(
            ui,
            replay_btn_eid(base),
            if is_dirty {
                tr_zh(zh, "Run modified", "按修改运行")
            } else {
                tr_zh(zh, "Replay", "重放调用")
            },
            true,
            kui::ProIcon.Play,
            kui::ProBtnStyle.Primary,
            p,
        ));
    } else {
        action_row = action_row.child(
            kui_ui::div(ui)
                .h(28.0)
                .px_pad(9.0)
                .rounded(7.0)
                .bg(p.primary)
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(kui::pro_icon(ui, kui::ProIcon.Play, 13.0, p.on_primary))
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Replay", "重放调用"))
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.on_primary)
                        .whitespace_nowrap()
                )
        );
    }

    let out_vtx_key = ((kui_ui::eid_hash(seed_key) & 0x0000FFFFFFFFFFFF) as i64) * 8
        + (if has_sel { status_code(sel_rec.status) } else { 7 });

    var input_box = kui_ui::div(ui)
        .w_full()
        .h(74.0)
        .px_pad(10.0)
        .py_pad(7.0)
        .rounded(7.0)
        .bg(card_bg)
        .border_1()
        .border_color(if ui.is_focus_visible(m.input_editor.id) { p.focus } else { p.line_strong })
        .font_mono()
        .child(ed_el);
    if interactive {
        input_box = input_box.id_u64(input_wrap_eid(base));
    }

    let detail_col = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_col()
        .gap(6.0)
        .child(input_hdr)
        .child(input_box)
        .child(
            kui_ui::text_el(ui, out_header)
                .text_size(10.5)
                .font_medium()
                .text_color(p.muted)
        )
        .child(kui::pro_view_transition(ui, out_box_vtx_eid(base), out_vtx_key, out_box))
        .child(action_row);

    let back_el = if interactive {
        render_compact_icon_btn(
            ui,
            drawer_back_eid(base),
            tr_zh(zh, "Back to map", "返回图谱"),
            kui::ProIcon.ArrowLeft,
            26.0,
            p,
        )
    } else {
        kui_ui::div(ui)
            .size(26.0)
            .flex_none()
            .rounded(7.0)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui::pro_icon(ui, kui::ProIcon.ArrowLeft, 13.5, p.muted))
    };

    // Drawer header
    var drawer_hdr = kui_ui::div(ui)
        .w_full()
        .h(34.0)
        .flex_row()
        .items_center()
        .gap(8.0)
        .border_b_1()
        .border_color(p.line)
        .child(back_el)
        .child(drawer_tool_tile(ui, tool_def, card_bg, p))
        .child(
            kui_ui::text_el(ui, localize_str(tool_def.name, zh))
                .text_size(13.0)
                .font_medium()
                .text_color(p.strong)
                .whitespace_nowrap()
        );
    if !narrow {
        drawer_hdr = drawer_hdr.child(
            kui_ui::text_el(ui, tool_def.description)
                .flex_1()
                .min_w_0()
                .truncate()
                .text_size(12.0)
                .text_color(p.muted)
        );
    } else {
        drawer_hdr = drawer_hdr.child(kui_ui::div(ui).flex_1());
    }
    drawer_hdr = drawer_hdr.child(tam_rolling_int_el(
        ui,
        drawer_call_cnt_eid(base),
        call_count,
        " ×",
        12.0,
        p.muted,
    ));

    let drawer_body = if narrow {
        kui_ui::div(ui)
            .w_full()
            .flex_col()
            .gap(10.0)
            .child(call_list)
            .child(detail_col)
    } else {
        kui_ui::div(ui)
            .w_full()
            .flex_row()
            .items_start()
            .gap(12.0)
            .child(kui_ui::div(ui).w(236.0).flex_none().child(call_list))
            .child(detail_col)
    };

    var panel_card = kui_ui::div(ui)
        .w_full()
        .p(12.0)
        .pt(8.0)
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line_strong)
        .shadow(tam_card_shadow(p.dark))
        .flex_col()
        .gap(8.0)
        .child(drawer_hdr)
        .child(drawer_body);
    if interactive {
        panel_card = panel_card.id_u64(calls_drawer_eid(base)).role(kgpui::Role.Group);
    }

    return panel_card, true;
}

// --- Main Render Entry Point (`ToolAccessMap::render`) ---

fn render(m: ToolAccessMap&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = is_zh(ui);
    let base = root_eid(m.id);
    let now = kui_ui::now_secs();
    if !m.clock_initialized {
        m.clock_initialized = true;
        m.boot_at = now;
    }
    let elapsed_s: f32 = max(0.0, (now - m.boot_at) as f32);

    // 1. Responsive width measurement (`narrow < 540.0` stacks vertically; desktop caps at 720.0)
    let same_vp = m.last_viewport_w > 0.5 && abs(m.last_viewport_w - ui.viewport_w) < 0.5;
    m.last_viewport_w = ui.viewport_w;
    let meas_w = ui.bounds_of(base).size.width;
    let next_w: f32 = if same_vp && meas_w > 1.0 {
        meas_w
    } else if ui.viewport_w > 1.0 {
        min(ui.viewport_w, MAX_MAP_W)
    } else {
        m.measured_width
    };
    if abs(next_w - m.measured_width) > 1.0 {
        m.measured_width = next_w;
        ui.request_animation_frame();
    }
    let stage_w = max(320.0, m.measured_width);
    let narrow = stage_w < NARROW_BREAKPOINT;

    // 2. Loading skeleton state
    if m.loading {
        if !rm { ui.request_animation_frame(); }
        return build_loading_skeleton(ui, base, stage_w, elapsed_s);
    }

    // 3. Empty state + interactive "Load sample map" CTA
    if m.empty || m.agents.len == 0 {
        if ui.was_clicked(restore_tam_eid(base)) {
            m.empty = false;
            m.tools = default_tools();
            load_default_agents_into(m);
            m.active_agent_id = buf32("coder");
            m.has_open_tool = false;
            m.open_tool_id.resize(0);
            m.has_last_open_tool = false;
            m.last_open_tool_id.resize(0);
            m.has_selected_call = false;
            m.selected_call_id.resize(0);
            m.has_editor_seeded_key = false;
            m.has_edited_input = false;
        } else {
            return build_empty_state(ui, base, p, zh);
        }
    }

    // 4. Process clicks, editor typing, Cmd/Ctrl+Return, Escape, Left/Right, & hover
    let aidx_pre = current_agent_index(m);
    if aidx_pre < 0 {
        return kui_ui::div(ui).id_u64(base);
    }
    process_interactions(m, ui, base, aidx_pre, rm, zh);

    // 5. Complete pending simulated replay after 0.85s (or immediately under reduced motion)
    complete_pending_replay_if_ready(m, ui, now, rm);

    let aidx = current_agent_index(m);
    if aidx < 0 {
        return kui_ui::div(ui).id_u64(base);
    }
    let agent = m.agents[aidx];

    // 6. Compute aggregate stats for active agent
    var accessible_count: i64 = 0;
    var ti_cnt: i64 = 0;
    while ti_cnt < m.tools.len {
        if agent_has_tool_idx(m, aidx, m.tools[ti_cnt].id) {
            accessible_count += 1;
        }
        ti_cnt += 1;
    }
    let total_tools = m.tools.len;
    var total_calls: i64 = 0;
    var running_calls: i64 = 0;
    var ci_cnt: i64 = 0;
    while ci_cnt < m.calls.len {
        if m.calls[ci_cnt].agent_idx == aidx {
            total_calls += 1;
            if m.calls[ci_cnt].rec.status == AccessRunStatus.Running {
                running_calls += 1;
            }
        }
        ci_cnt += 1;
    }

    // Surface palette tokens (1:1 with tool_access_map.rs L1028-1070)
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };
    let well_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.035) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.025) };
    let fill_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.07) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.05) };
    let wire_used = if p.dark { kui_ui::rgb(0x0190fe) } else { kui_ui::rgb(0x83c7fe) };
    let wire_glint = if p.dark { kui_ui::rgb(0xb9e0ff) } else { kui_ui::rgb(0x0190fe) };
    let wire_off = if p.dark { kui_ui::rgb(0x3a3a3f) } else { kui_ui::rgb(0xd9d9dc) };
    let brand_bg = if p.dark {
        kui_ui::rgb(0x0077ff).opacity(58.0 / 255.0)
    } else {
        kui_ui::rgb(0x008ff5).opacity(25.0 / 255.0)
    };
    let brand_fg = if p.dark { kui_ui::rgb(0x70b8ff) } else { kui_ui::rgb(0x006dcb) };

    // 7. Pre-sample per-tool spotlight & wire illumination springs (`tmap-vis` / `tmap-spt`)
    let has_focus_tid = m.has_hovered_tool || m.has_open_tool;
    let focus_tid = if m.has_hovered_tool { m.hovered_tool_id } else { m.open_tool_id };

    var tool_vis: f32[..16] = [];
    var tool_spt: f32[..16] = [];
    tool_vis.resize(m.tools.len, 1.0);
    tool_spt.resize(m.tools.len, 0.0);
    var any_spt_lit = false;

    var si: i64 = 0;
    while si < m.tools.len {
        let tid = m.tools[si].id;
        let allowed = agent_has_tool_idx(m, aidx, tid);
        var target_vis: f32 = if allowed { 1.0 } else { 0.45 };
        var target_spt: f32 = 0.0;
        if has_focus_tid {
            if bytes_eq(focus_tid, tid) {
                target_vis = 1.0;
                target_spt = 1.0;
            } else if allowed {
                target_vis = 0.30;
                target_spt = 0.0;
            } else {
                target_vis = 0.22;
                target_spt = 0.0;
            }
        } else if m.hovered_agent_hub {
            if allowed {
                target_vis = 1.0;
                target_spt = 0.85;
            } else {
                target_vis = 0.22;
                target_spt = 0.0;
            }
        }
        let vis = kui::pro_spring_f32(ui, tmap_vis_eid(base, tid), target_vis, 0.22);
        let spt = kui::pro_spring_f32(ui, tmap_spt_eid(base, tid), target_spt, 0.20);
        tool_vis[si] = vis;
        tool_spt[si] = spt;
        if spt > 0.5 { any_spt_lit = true; }
        si += 1;
    }

    let has_pulse = !rm;
    let pulse_t: f32 = if rm { 0.0 } else { kui_ui::clamp01(frac_f32(elapsed_s / PULSE_PERIOD_S)) };
    if !rm && (running_calls > 0 || any_spt_lit) {
        ui.request_animation_frame();
    }

    // 8. Header Bar with rolling tool & call counts (1:1 with tool_access_map.rs L1071-1160)
    var tools_sfx: u8[..32] = [];
    tools_sfx.append(" / ");
    format(tools_sfx, total_tools);
    tools_sfx.append(if zh { " 个工具" } else { " tools" });

    let calls_sfx = if zh {
        " 次调用"
    } else if total_calls == 1 {
        " call"
    } else {
        " calls"
    };

    var right_hdr = kui_ui::div(ui).flex_row().items_center().gap(8.0);
    if running_calls > 0 {
        var run_lbl: u8[..32] = [];
        format(run_lbl, running_calls);
        if !narrow {
            run_lbl.append(if zh { " 项运行中" } else { " running" });
        }
        right_hdr = right_hdr.child(
            kui_ui::div(ui)
                .h(18.0)
                .pl(5.0)
                .pr(6.0)
                .flex_none()
                .rounded(4.0)
                .bg(brand_bg)
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(spinning_ring_el(ui, 9.5, 1.5, brand_fg, elapsed_s, !rm))
                .child(
                    kui_ui::text_el(ui, run_lbl)
                        .text_size(11.0)
                        .font_medium()
                        .text_color(brand_fg)
                        .whitespace_nowrap()
                )
        );
    }

    var counts_row = kui_ui::div(ui).flex_row().items_center().gap(5.0);
    if !narrow {
        counts_row = counts_row
            .child(tam_rolling_int_el(ui, acc_cnt_eid(base), accessible_count, tools_sfx, 12.0, p.muted))
            .child(kui_ui::text_el(ui, "·").text_size(12.0).text_color(p.faint));
    }
    counts_row = counts_row.child(
        tam_rolling_int_el(ui, call_cnt_eid(base), total_calls, calls_sfx, 12.0, p.muted)
    );
    right_hdr = right_hdr.child(counts_row);

    let head_bar = kui_ui::div(ui)
        .w_full()
        .pb(10.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(kui::pro_svg(ui, HUB_MARK_SVG, 16.0, 24.0, p.muted))
                .child(
                    kui_ui::text_el(ui, localize_str(m.title, zh))
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.strong)
                        .whitespace_nowrap()
                )
        )
        .child(right_hdr);

    // 9. Agent Tabs Strip with sliding `pro_pill_indicator` (1:1 with tool_access_map.rs L1162-1233)
    let tabs_eid = agent_tabs_eid(base);
    let sel_tab_eid = atab_eid(base, agent.id);
    let pill_ready = ui.bounds_of(tabs_eid).size.width >= 1.0 && ui.bounds_of(sel_tab_eid).size.height >= 1.0;

    var agent_tabs = kui_ui::div(ui)
        .id_u64(tabs_eid)
        .role(kgpui::Role.TabList)
        .relative()
        .w_full()
        .pb(6.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(6.0)
        .child(kui::pro_pill_indicator(ui, tabs_eid, sel_tab_eid, 7.0, card_bg, p.line_strong, !p.dark));

    var ai: i64 = 0;
    while ai < m.agents.len {
        let ag = m.agents[ai];
        let sel = bytes_eq(ag.id, agent.id);
        let ag_name = localize_str(ag.name, zh);
        var tab_el = kui_ui::div(ui)
            .id_u64(atab_eid(base, ag.id))
            .role(kgpui::Role.Tab)
            .aria_label(ag_name)
            .selected(sel)
            .tab_index(if sel { 0 } else { -1 })
            .relative()
            .h(28.0)
            .pl(5.0)
            .pr(10.0)
            .flex_none()
            .rounded(7.0)
            .bg(if sel { if pill_ready { kgpui::transparent_black() } else { card_bg } } else { fill_bg })
            .when(!sel) { it.hover_bg(p.chip_hover) }
            .when(sel && !pill_ready) { it.border_1().border_color(p.line_strong) }
            .when(sel && !pill_ready && !p.dark) { it.shadow_sm() }
            .cursor_pointer()
            .focus_ring(p.focus)
            .flex_row()
            .items_center()
            .gap(6.0)
            .child(
                kui_ui::div(ui)
                    .size(18.0)
                    .flex_none()
                    .rounded(5.0)
                    .bg(card_bg)
                    .border_1()
                    .border_color(p.line)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(app_artwork_or_icon(ui, ag.model, 11.0, kui::ProIcon.Sparkles, 10.0, p.text))
            )
            .child(
                kui_ui::text_el(ui, ag_name)
                    .text_size(12.0)
                    .font_medium()
                    .text_color(if sel { p.strong } else { p.text })
                    .whitespace_nowrap()
            );
        agent_tabs = agent_tabs.child(tab_el);
        ai += 1;
    }

    // 10. Center Agent Hub Card (1:1 with tool_access_map.rs L1235-1360, NO extra caption)
    let st_label = match agent.status {
        Running => tr_zh(zh, "Running", "运行中"),
        Waiting => tr_zh(zh, "Needs you", "待确认"),
        Done => tr_zh(zh, "Done", "已完成"),
        Failed => tr_zh(zh, "Failed", "失败"),
        Queued => tr_zh(zh, "Queued", "排队中"),
    };
    let st_bg = match agent.status {
        Running => brand_bg,
        Waiting => p.amber_soft,
        Done => p.green_soft,
        Failed => p.red_soft,
        Queued => fill_bg,
    };
    let st_fg = match agent.status {
        Running => brand_fg,
        Waiting => p.amber_ink,
        Done => p.green_ink,
        Failed => p.red_ink,
        Queued => p.text,
    };
    let st_spin = agent.status == AccessRunStatus.Running;

    var status_pill = kui_ui::div(ui)
        .h(18.0)
        .px_pad(6.0)
        .flex_none()
        .rounded(4.0)
        .bg(st_bg)
        .flex_row()
        .items_center()
        .gap(4.0);
    if st_spin {
        status_pill = status_pill.child(spinning_ring_el(ui, 9.5, 1.5, st_fg, elapsed_s, !rm));
    }
    if agent.status == AccessRunStatus.Done {
        status_pill = status_pill.child(
            kui::pro_check_draw(ui, hub_done_eid(base, agent.id), true, 12.0, false, st_fg)
        );
    }
    status_pill = status_pill.child(
        kui_ui::text_el(ui, st_label)
            .text_size(11.0)
            .font_medium()
            .text_color(st_fg)
            .whitespace_nowrap()
    );

    let hub_vtx_key = (kui_ui::eid_hash(agent.id) & 0x0000FFFFFFFFFFFF) as i64;
    let agent_card_inner = kui::pro_view_transition(
        ui,
        hub_vtx_eid(base),
        hub_vtx_key,
        kui_ui::div(ui)
            .w_full()
            .flex_col()
            .gap(6.0)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_start()
                    .gap(8.0)
                    .min_w_0()
                    .child(
                        kui_ui::div(ui)
                            .size(24.0)
                            .flex_none()
                            .rounded(6.0)
                            .bg(card_bg)
                            .border_1()
                            .border_color(p.line)
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .child(app_artwork_or_icon(ui, agent.model, 13.0, kui::ProIcon.Sparkles, 12.0, p.ink))
                    )
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .flex_col()
                            .child(
                                kui_ui::text_el(ui, localize_str(agent.name, zh))
                                    .w_full()
                                    .truncate()
                                    .text_size(13.0)
                                    .line_height(16.0)
                                    .font_medium()
                                    .text_color(p.strong)
                            )
                            .child(
                                kui_ui::text_el(ui, agent.model)
                                    .w_full()
                                    .truncate()
                                    .text_size(11.0)
                                    .line_height(14.0)
                                    .text_color(p.muted)
                            )
                    )
                    .child(status_pill)
            )
            .child(
                kui_ui::text_el(ui, localize_str(agent.task, zh))
                    .w_full()
                    .text_size(12.0)
                    .line_height(16.0)
                    .text_color(p.text)
            ),
    );

    let agent_w: f32 = if narrow { stage_w } else { AGENT_HUB_W };
    var agent_hub_card = kui_ui::div(ui)
        .id_u64(hub_agent_card_eid(base))
        .p(10.0)
        .rounded(10.0)
        .bg(card_bg)
        .border_1()
        .border_color(if m.hovered_agent_hub { brand_fg.opacity(0.55) } else { p.line })
        .when(!p.dark) { it.shadow(tam_shadow_xs()) }
        .child(agent_card_inner);
    if narrow {
        agent_hub_card = agent_hub_card.w_full();
    } else {
        agent_hub_card = agent_hub_card.w(agent_w);
    }

    // 11. Symmetrical Map Layer (1:1 with tool_access_map.rs L1610-1820)
    let left_n = (m.tools.len + 1) / 2;
    let right_n = m.tools.len - left_n;
    let rows_max = max(1, max(left_n, right_n));
    let map_h = max(MAP_MIN_H, rows_max * ROW_PITCH + 16.0);

    let map_layer = if narrow {
        var grid = kui_ui::div(ui).w_full().flex_col().gap(8.0);
        var ti: i64 = 0;
        while ti < m.tools.len {
            let btn, _ = build_tool_card(
                ui, m, base, aidx, m.tools[ti], false, 0.0, tool_vis[ti],
                elapsed_s, rm, zh, card_bg, brand_bg, brand_fg, p,
            );
            grid = grid.child(btn);
            ti += 1;
        }
        kui_ui::div(ui)
            .id_u64(map_box_eid(base))
            .w_full()
            .flex_col()
            .gap(10.0)
            .child(agent_hub_card)
            .child(grid)
    } else {
        let eff_w = min(stage_w, MAX_MAP_W);
        let tool_w = TOOL_CARD_W;
        let agent_x = (eff_w - agent_w) * 0.5;
        let agent_y = (map_h - AGENT_HUB_EST_H) * 0.5;
        let cy_mid = map_h * 0.5;

        var left_specs: WireSpec[..16] = [];
        var right_specs: WireSpec[..16] = [];
        left_specs.resize(left_n, WireSpec {});
        right_specs.resize(right_n, WireSpec {});

        let left_span: f32 = max(0, left_n - 1) * ROW_PITCH;
        let left_top0 = cy_mid - left_span * 0.5 - TOOL_CARD_HALF_H;
        let right_span: f32 = max(0, right_n - 1) * ROW_PITCH;
        let right_top0 = cy_mid - right_span * 0.5 - TOOL_CARD_HALF_H;

        // First compute wire specs so the canvas paints beneath cards
        var li_s: i64 = 0;
        while li_s < left_n {
            let ty = left_top0 + li_s * ROW_PITCH;
            let st, _, _, _ = classify_tool_for_agent(m, aidx, m.tools[li_s].id);
            left_specs[li_s] = WireSpec {
                tx: 0.0,
                ty: ty,
                stand: st,
                vis: tool_vis[li_s],
                spt: tool_spt[li_s],
            };
            li_s += 1;
        }
        var ri_s: i64 = 0;
        while ri_s < right_n {
            let tidx = left_n + ri_s;
            let tx = eff_w - tool_w;
            let ty = right_top0 + ri_s * ROW_PITCH;
            let st, _, _, _ = classify_tool_for_agent(m, aidx, m.tools[tidx].id);
            right_specs[ri_s] = WireSpec {
                tx: tx,
                ty: ty,
                stand: st,
                vis: tool_vis[tidx],
                spt: tool_spt[tidx],
            };
            ri_s += 1;
        }

        let wires = build_wires_canvas(
            ui, base, eff_w, map_h, agent_x, agent_w, cy_mid, tool_w,
            left_specs, right_specs, has_pulse, pulse_t,
            wire_used, wire_glint, wire_off, p.red, card_bg,
        );

        var box_map = kui_ui::div(ui)
            .id_u64(map_box_eid(base))
            .w(eff_w)
            .h(map_h)
            .relative()
            .child(wires)
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .left(agent_x)
                    .top(agent_y)
                    .child(agent_hub_card)
            );

        var li: i64 = 0;
        while li < left_n {
            let ty = left_top0 + li * ROW_PITCH;
            let btn, _ = build_tool_card(
                ui, m, base, aidx, m.tools[li], true, tool_w, tool_vis[li],
                elapsed_s, rm, zh, card_bg, brand_bg, brand_fg, p,
            );
            box_map = box_map.child(kui_ui::div(ui).absolute().left(0.0).top(ty).child(btn));
            li += 1;
        }

        var ri: i64 = 0;
        while ri < right_n {
            let tidx = left_n + ri;
            let tx = eff_w - tool_w;
            let ty = right_top0 + ri * ROW_PITCH;
            let btn, _ = build_tool_card(
                ui, m, base, aidx, m.tools[tidx], true, tool_w, tool_vis[tidx],
                elapsed_s, rm, zh, card_bg, brand_bg, brand_fg, p,
            );
            box_map = box_map.child(kui_ui::div(ui).absolute().left(tx).top(ty).child(btn));
            ri += 1;
        }

        kui_ui::div(ui).w_full().flex_row().justify_center().child(box_map)
    };

    // 12. Call History & Replay Drawer with `pro_phase` presence (1:1 with tool_access_map.rs L1822-2240)
    let drawer_open = m.has_open_tool;
    let pres_amt = kui::pro_phase(ui, drawer_pres_eid(base), drawer_open, 0.22, 0.16);
    let show_drawer = drawer_open || pres_amt > 0.005;
    let has_drawer_tid = m.has_open_tool || m.has_last_open_tool;
    let drawer_tid = if m.has_open_tool { m.open_tool_id } else { m.last_open_tool_id };

    var has_drawer_el = false;
    var drawer_wrapped = kui_ui::div(ui);
    if show_drawer && has_drawer_tid {
        let panel_card, ok = build_drawer_panel(
            ui, m, base, aidx, drawer_tid, drawer_open, narrow, elapsed_s, rm, zh,
            card_bg, well_bg, fill_bg, brand_bg, brand_fg, p,
        );
        if ok {
            has_drawer_el = true;
            drawer_wrapped = kui_ui::div(ui)
                .w_full()
                .relative()
                .top(6.0 * (1.0 - pres_amt))
                .opacity(pres_amt)
                .child(panel_card);
        }
    }

    let stage_body = if drawer_open {
        var wrap = kui_ui::div(ui).w_full();
        if has_drawer_el {
            wrap = wrap.child(drawer_wrapped);
        }
        wrap
    } else {
        var wrap = kui_ui::div(ui).w_full().relative().child(map_layer);
        if has_drawer_el {
            wrap = wrap.child(kui_ui::div(ui).absolute().inset_0().child(drawer_wrapped));
        }
        wrap
    };

    // 13. Root Container (`Role.Group`, `focus_ring`, overlay `pro_timed_toast`)
    var root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(localize_str(m.title, zh))
        .tab_index(0)
        .focus_ring(p.focus)
        .w_full()
        .max_w(MAX_MAP_W)
        .relative()
        .flex_col()
        .child(head_bar)
        .child(agent_tabs)
        .child(stage_body);

    if m.has_toast {
        let age = now - m.toast_timer.started - m.toast_timer.paused;
        if age >= 2.60 {
            m.has_toast = false;
        } else {
            // Anchor floating toast cleanly below the bottom-right edge so it never occludes the Replay button
            root = root.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(0.0)
                    .right(0.0)
                    .bottom(-54.0)
                    .h(50.0)
                    .child(kui::pro_timed_toast(ui, toast_eid(base), m.toast_timer, m.toast_msg))
            );
        }
    }

    kui_ui::div(ui).w_full().flex_col().items_center().child(root)
}

// Alternate argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, m: ToolAccessMap&) -> kui_ui::El {
    render(m, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: ToolAccessMap[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("tool-access-map"); }
    var out: u8[..48] = [];
    out.append("tool-access-map-");
    format(out, slot);
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(ToolAccessMap {}); }
    let inst .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        inst = new(sid);
    }
    inst.render(ui)
}
