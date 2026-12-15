// Spatial single-agent workbench connecting requester, live agent, attached files, and tools.
// 1:1 source-accurate pure-K port of upstream KUI:
//   - registry/src/components/agent_workbench.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs ("agent-workbench")

namespace kui_agent_workbench;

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

const MAX_FACTS: i64 = 6;
const MAX_FILES: i64 = 16;
const MAX_TOOLS: i64 = 16;
const MAX_STEPS: i64 = 16;
const MAX_EVENTS: i64 = 32;

// Upstream macOS folder and document artwork (gradients baked into crisp flat/shaded SVG layers for KGPUI).
let MAC_FOLDER_SVG: const u8[:] = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 32 26\" width=\"36\" height=\"30\"><path d=\"M3.2 0h7.6c1.1 0 1.8.3 2.6 1l1.5 1.3c.6.5 1.2.7 2 .7h11.9A3.2 3.2 0 0 1 32 6.2v16.6a3.2 3.2 0 0 1-3.2 3.2H3.2A3.2 3.2 0 0 1 0 22.8V3.2A3.2 3.2 0 0 1 3.2 0Z\" fill=\"#3694D8\"/><rect y=\"5\" width=\"32\" height=\"21\" rx=\"3.2\" fill=\"#6DC4F7\"/><rect y=\"15.5\" width=\"32\" height=\"10.5\" rx=\"3.2\" fill=\"#5BB6EE\" opacity=\"0.55\"/><rect x=\"0.6\" y=\"5.3\" width=\"30.8\" height=\"0.8\" rx=\"0.4\" fill=\"#ffffff\" opacity=\"0.28\"/><rect y=\"21.2\" width=\"32\" height=\"0.7\" fill=\"#ffffff\" opacity=\"0.22\"/><rect y=\"22.8\" width=\"32\" height=\"0.7\" fill=\"#ffffff\" opacity=\"0.16\"/></svg>";

let EXCEL_FILE_SVG: const u8[:] = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 32 32\" width=\"32\" height=\"32\"><path d=\"M19.581 15.35 8.512 13.4v14.409A1.192 1.192 0 0 0 9.705 29h19.1A1.192 1.192 0 0 0 30 27.809V22.5Z\" fill=\"#185C37\"/><path d=\"M19.581 3H9.705A1.192 1.192 0 0 0 8.512 4.191V9.5L19.581 16l5.861 1.95L30 16V9.5Z\" fill=\"#21A366\"/><path d=\"M8.512 9.5h11.069V16H8.512Z\" fill=\"#107C41\"/><path d=\"M28.806 3h-9.225v6.5H30V4.191A1.192 1.192 0 0 0 28.806 3Z\" fill=\"#33C481\"/><path d=\"M19.581 16H30v6.5H19.581Z\" fill=\"#107C41\"/><rect x=\"2\" y=\"8\" width=\"16\" height=\"16\" rx=\"1.19\" fill=\"#107C41\"/><path d=\"m5.9 20.4 3.27-5.07-3-5.04h2.4l1.64 3.2c.15.3.25.53.3.68h.02c.1-.24.22-.46.34-.7l1.75-3.18h2.21l-3.07 5.01 3.15 5.1h-2.36l-1.89-3.54a2.86 2.86 0 0 1-.22-.47h-.03a2.2 2.2 0 0 1-.22.46l-1.95 3.55Z\" fill=\"#ffffff\"/></svg>";

let WORD_FILE_SVG: const u8[:] = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 32 32\" width=\"32\" height=\"32\"><path d=\"M28.806 3H9.705A1.192 1.192 0 0 0 8.512 4.191V9.5L19.581 12.75 30 9.5V4.191A1.192 1.192 0 0 0 28.806 3Z\" fill=\"#41A5EE\"/><path d=\"M30 9.5H8.512V16l11.069 1.95L30 16Z\" fill=\"#2B7CD3\"/><path d=\"M8.512 16v6.5l10.418 1.3L30 22.5V16Z\" fill=\"#185ABD\"/><path d=\"M9.705 29h19.1A1.192 1.192 0 0 0 30 27.809V22.5H8.512v5.309A1.192 1.192 0 0 0 9.705 29Z\" fill=\"#103F91\"/><rect x=\"2\" y=\"8\" width=\"16\" height=\"16\" rx=\"1.19\" fill=\"#185ABD\"/><path d=\"M7.05 19.1c.04.27.06.5.07.7h.03c.02-.19.05-.42.1-.69l.11-.6 1.24-5.33h1.6l1.29 5.25c.07.31.13.62.16.94h.03c.03-.31.07-.61.12-.91l1.03-5.28h1.46l-1.8 7.64h-1.71l-1.23-5.07a7.6 7.6 0 0 1-.12-.62 5.6 5.6 0 0 1-.06-.4h-.02l-.08.44c-.03.17-.07.36-.11.56l-1.15 5.09H6.39l-1.84-7.64h1.5l1.13 5.35c.03.11.05.25.07.42Z\" fill=\"#ffffff\"/></svg>";

let PDF_FILE_SVG: const u8[:] = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\" width=\"32\" height=\"32\"><rect x=\"2\" y=\"2\" width=\"20\" height=\"20\" rx=\"5\" fill=\"#B30B00\"/><path d=\"M17.6 14.05c-.62-.63-2.3-.37-2.7-.32-.6-.57-1-1.27-1.15-1.52.21-.62.36-1.24.37-1.9 0-.57-.23-1.19-.87-1.19-.23 0-.45.14-.57.33-.28.48-.17 1.45.27 2.45a15.7 15.7 0 0 1-1.03 2.58c-.95.37-2.95 1.29-3.14 2.3-.06.3.04.6.27.79.23.18.5.25.78.25 1.13 0 2.26-1.55 3.03-2.89.65-.21 1.67-.52 2.69-.7 1.2 1.06 2.25 1.23 2.79 1.23.73 0 1-.32 1.08-.53.15-.37.03-.78-.1-.88Zm-.75.52c-.04.22-.26.37-.6.37-.08 0-.17-.01-.26-.04-.61-.15-1.18-.45-1.67-.85.41-.06 1.34-.15 2.01 0 .26.07.53.23.52.52Zm-4.22-5.13c.04-.07.12-.11.2-.11.21 0 .25.25.25.46-.02.48-.11.95-.27 1.41-.35-.92-.28-1.56-.18-1.76Zm-.04 4.39c.25-.48.6-1.37.73-1.74.28.47.75 1.02 1 1.27 0 .02-.98.21-1.73.47Zm-1.84 1.24c-.72 1.18-1.46 1.93-1.86 1.93a.38.38 0 0 1-.21-.06.32.32 0 0 1-.12-.28c.05-.43.88-1.05 2.19-1.59Z\" fill=\"#ffffff\"/></svg>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:agent_workbench:slot0",  "demo:agent_workbench:slot1",
    "demo:agent_workbench:slot2",  "demo:agent_workbench:slot3",
    "demo:agent_workbench:slot4",  "demo:agent_workbench:slot5",
    "demo:agent_workbench:slot6",  "demo:agent_workbench:slot7",
    "demo:agent_workbench:slot8",  "demo:agent_workbench:slot9",
    "demo:agent_workbench:slot10", "demo:agent_workbench:slot11",
    "demo:agent_workbench:slot12", "demo:agent_workbench:slot13",
    "demo:agent_workbench:slot14", "demo:agent_workbench:slot15",
];

// --- UTF-8 Safe Fixed-Buffer & String Helpers ---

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

fn buf224(src: const u8[:]) -> u8[..224] {
    var out: u8[..224] = [];
    let n = utf8_clip(src, 224);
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

fn ascii_lower(ch: u8) -> u8 {
    if ch >= 'A' && ch <= 'Z' { ch + 32 } else { ch }
}

fn is_ascii_ws(ch: u8) -> bool {
    ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n'
}

fn trim_ws(src: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    while lo < src.len && is_ascii_ws(src[lo]) { lo += 1; }
    var hi: i64 = src.len;
    while hi > lo && is_ascii_ws(src[hi - 1]) { hi -= 1; }
    src[lo..hi]
}

fn ends_with_ci(src: const u8[:], suffix: const u8[:]) -> bool {
    let trimmed = trim_ws(src);
    if trimmed.len < suffix.len { return false; }
    let off = trimmed.len - suffix.len;
    var idx: i64 = 0;
    while idx < suffix.len {
        if ascii_lower(trimmed[off + idx]) != ascii_lower(suffix[idx]) { return false; }
        idx += 1;
    }
    true
}

// --- Deterministic ElementId Helpers ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn stage_eid(base: u64) -> u64 { eid_key(base, "stage") }
fn user_card_eid(base: u64) -> u64 { eid_key(base, "user-card") }
fn agent_hit_eid(base: u64) -> u64 { eid_key(base, "agent-hit") }
fn work_log_eid(base: u64) -> u64 { eid_key(base, "work-log") }
fn files_card_eid(base: u64) -> u64 { eid_key(base, "files-card") }
fn file_row_eid(base: u64, fid: const u8[:]) -> u64 { eid_key(eid_key(base, "file-"), fid) }
fn tool_hit_eid(base: u64, tid: const u8[:]) -> u64 { eid_key(eid_key(base, "tool-"), tid) }
fn tool_overflow_eid(base: u64) -> u64 { eid_key(base, "tool-overflow") }
fn info_pop_eid(base: u64) -> u64 { eid_key(base, "info-pop") }
fn pop_close_eid(base: u64) -> u64 { eid_key(base, "pop-close") }
fn restore_demo_eid(base: u64) -> u64 { eid_key(base, "restore-demo") }

// --- Public Domain Types (1:1 Rust Parity) ---

// Key-value detail line displayed in the info popover of an agent, file, or tool.
struct WorkbenchFact {
    label: u8[..48] = [],
    value: u8[..80] = [],
}

fn fact_new(label: const u8[:], value: const u8[:]) -> WorkbenchFact {
    WorkbenchFact {
        label: buf48(label),
        value: buf80(value),
    }
}

// Requester card specification on the left side of `AgentWorkbench`.
struct WorkbenchUser {
    name: u8[..64] = [],
    message: u8[..224] = [],
    presence: kui::ProPresence = kui::ProPresence.Hidden,
}

fn user_new(name: const u8[:], message: const u8[:]) -> WorkbenchUser {
    WorkbenchUser {
        name: buf64(name),
        message: buf224(message),
        presence: kui::ProPresence.Hidden,
    }
}

fn with_presence(user: WorkbenchUser, presence: kui::ProPresence) -> WorkbenchUser {
    var out = user;
    out.presence = presence;
    out
}

// Central agent specification in `AgentWorkbench`.
struct WorkbenchAgent {
    id: u8[..48] = [],
    name: u8[..64] = [],
    subtitle: u8[..96] = [],
    details: WorkbenchFact[..6] = [],
}

fn agent_new(id: const u8[:], name: const u8[:]) -> WorkbenchAgent {
    WorkbenchAgent {
        id: buf48(id),
        name: buf64(name),
        subtitle: [],
        details: [],
    }
}

fn with_subtitle(agent: WorkbenchAgent, subtitle: const u8[:]) -> WorkbenchAgent {
    var out = agent;
    out.subtitle = buf96(subtitle);
    out
}

fn with_details(agent: WorkbenchAgent, details: const WorkbenchFact[:]) -> WorkbenchAgent {
    var out = agent;
    out.details.clear();
    let lim = min(details.len, MAX_FACTS);
    var idx: i64 = 0;
    while idx < lim {
        out.details.push(details[idx]);
        idx += 1;
    }
    out
}

fn with_detail(agent: WorkbenchAgent, label: const u8[:], value: const u8[:]) -> WorkbenchAgent {
    var out = agent;
    if out.details.len < MAX_FACTS {
        out.details.push(fact_new(label, value));
    }
    out
}

// Uploaded attachment item listed under the macOS folder on the right of `AgentWorkbench`.
struct WorkbenchFile {
    id: u8[..48] = [],
    name: u8[..80] = [],
    meta: u8[..48] = [],
    details: WorkbenchFact[..6] = [],
}

fn file_new(id: const u8[:], name: const u8[:], meta: const u8[:]) -> WorkbenchFile {
    WorkbenchFile {
        id: buf48(id),
        name: buf80(name),
        meta: buf48(meta),
        details: [],
    }
}

fn with_details(fl: WorkbenchFile, details: const WorkbenchFact[:]) -> WorkbenchFile {
    var out = fl;
    out.details.clear();
    let lim = min(details.len, MAX_FACTS);
    var idx: i64 = 0;
    while idx < lim {
        out.details.push(details[idx]);
        idx += 1;
    }
    out
}

fn with_detail(fl: WorkbenchFile, label: const u8[:], value: const u8[:]) -> WorkbenchFile {
    var out = fl;
    if out.details.len < MAX_FACTS {
        out.details.push(fact_new(label, value));
    }
    out
}

// Connected tool card arrayed along the bottom row of `AgentWorkbench`.
struct WorkbenchTool {
    id: u8[..48] = [],
    name: u8[..64] = [],
    app: u8[..48] = [],
    scope: u8[..96] = [],
    last: u8[..96] = [],
    when: u8[..48] = [],
    details: WorkbenchFact[..6] = [],
}

fn tool_new(id: const u8[:], name: const u8[:], scope: const u8[:]) -> WorkbenchTool {
    WorkbenchTool {
        id: buf48(id),
        name: buf64(name),
        app: buf48(name),
        scope: buf96(scope),
        last: [],
        when: [],
        details: [],
    }
}

fn with_app(tl: WorkbenchTool, app: const u8[:]) -> WorkbenchTool {
    var out = tl;
    out.app = buf48(app);
    out
}

fn with_last(tl: WorkbenchTool, last: const u8[:], when: const u8[:]) -> WorkbenchTool {
    var out = tl;
    out.last = buf96(last);
    out.when = buf48(when);
    out
}

fn with_details(tl: WorkbenchTool, details: const WorkbenchFact[:]) -> WorkbenchTool {
    var out = tl;
    out.details.clear();
    let lim = min(details.len, MAX_FACTS);
    var idx: i64 = 0;
    while idx < lim {
        out.details.push(details[idx]);
        idx += 1;
    }
    out
}

fn with_detail(tl: WorkbenchTool, label: const u8[:], value: const u8[:]) -> WorkbenchTool {
    var out = tl;
    if out.details.len < MAX_FACTS {
        out.details.push(fact_new(label, value));
    }
    out
}

// Single step in the agent's chronological execution log.
struct WorkbenchStep {
    id: u8[..48] = [],
    text: u8[..128] = [],
    at: u8[..48] = [],
    has_file_id: bool = false,
    file_id: u8[..48] = [],
    running: bool = false,
}

fn step_new(id: const u8[:], text: const u8[:], at: const u8[:]) -> WorkbenchStep {
    WorkbenchStep {
        id: buf48(id),
        text: buf128(text),
        at: buf48(at),
        has_file_id: false,
        file_id: [],
        running: false,
    }
}

fn with_file_id(st: WorkbenchStep, file_id: const u8[:]) -> WorkbenchStep {
    var out = st;
    out.has_file_id = true;
    out.file_id = buf48(file_id);
    out
}

fn with_running(st: WorkbenchStep, running: bool) -> WorkbenchStep {
    var out = st;
    out.running = running;
    out
}

// Interactive card target whose detail popover can open inside `AgentWorkbench`.
enum WorkbenchTarget {
    None,
    Agent,
    File { id: u8[..48] },
    Tool { id: u8[..48] },
}

fn target_none() -> WorkbenchTarget { WorkbenchTarget.None }
fn target_agent() -> WorkbenchTarget { WorkbenchTarget.Agent }
fn target_file(id: const u8[:]) -> WorkbenchTarget { WorkbenchTarget.File { id: buf48(id) } }
fn target_tool(id: const u8[:]) -> WorkbenchTarget { WorkbenchTarget.Tool { id: buf48(id) } }

fn target_is_none(t: WorkbenchTarget) -> bool {
    match t {
        None => true,
        _ => false,
    }
}

fn target_is_agent(t: WorkbenchTarget) -> bool {
    match t {
        Agent => true,
        _ => false,
    }
}

fn target_is_files(t: WorkbenchTarget) -> bool {
    match t {
        File _ => true,
        _ => false,
    }
}

fn target_matches_file(t: WorkbenchTarget, fid: const u8[:]) -> bool {
    match t {
        File f => bytes_eq(f.id, fid),
        _ => false,
    }
}

fn target_matches_tool(t: WorkbenchTarget, tid: const u8[:]) -> bool {
    match t {
        Tool tl => bytes_eq(tl.id, tid),
        _ => false,
    }
}

fn target_eq(a: WorkbenchTarget, b: WorkbenchTarget) -> bool {
    match a {
        None => target_is_none(b),
        Agent => target_is_agent(b),
        File fa => target_matches_file(b, fa.id),
        Tool ta => target_matches_tool(b, ta.id),
    }
}

// Typed events emitted by `AgentWorkbench`.
enum AgentWorkbenchEvent {
    TargetInspected { target: WorkbenchTarget },
    StepAdvanced { index: i64, step_id: u8[..48] },
    LiveToggled { live: bool },
    Reset,
}

// --- Canonical Defaults (Exact Rust Parity) ---

fn default_user() -> WorkbenchUser {
    user_new(
        "Ryan Brooks",
        "Find 30 minutes with Marc next week and send him the Q4 budget before we meet.",
    )
}

fn default_agent() -> WorkbenchAgent {
    agent_new("assistant", "Assistant")
        .with_subtitle("Works in your Google account")
        .with_detail("Model", "Claude Sonnet 4.5")
        .with_detail("Account", "ryan@lumen.co")
        .with_detail("Guardrail", "Ask before external sends")
}

fn default_files() -> WorkbenchFile[..16] {
    var out: WorkbenchFile[..16] = [];
    out.push(
        file_new("budget", "budget-q4.xlsx", "48 KB")
            .with_detail("Type", "Excel workbook")
            .with_detail("Sheets", "Summary, Headcount, Runway")
            .with_detail("Updated", "Today, 09:14")
    );
    out.push(
        file_new("brief", "kickoff-brief.docx", "6 pages")
            .with_detail("Type", "Word document")
            .with_detail("Author", "Ryan Brooks")
            .with_detail("Updated", "Yesterday")
    );
    out.push(
        file_new("contract", "vendor-contract.pdf", "12 pages")
            .with_detail("Type", "PDF document")
            .with_detail("Status", "Signed")
            .with_detail("Updated", "Nov 10")
    );
    out
}

fn default_tools() -> WorkbenchTool[..16] {
    var out: WorkbenchTool[..16] = [];
    out.push(
        tool_new("gmail", "Gmail", "Read & send · ryan@lumen.co")
            .with_last("Sent the weekly digest", "2h ago")
            .with_detail("Account", "ryan@lumen.co")
            .with_detail("Permissions", "Read threads & send drafts")
            .with_detail("Rate limit", "60 sends / hr")
    );
    out.push(
        tool_new("calendar", "Google Calendar", "Read & book · Work")
            .with_last("Moved the design review", "Yesterday")
            .with_detail("Calendar", "Work · America/New_York")
            .with_detail("Permissions", "Free/busy & hold slots")
            .with_detail("Default duration", "30 minutes")
    );
    out.push(
        tool_new("drive", "Google Drive", "Read · Q4 planning")
            .with_last("Found the Q3 report", "Mon")
            .with_detail("Folder", "Lumen / Q4 planning")
            .with_detail("Permissions", "Read-only access")
            .with_detail("Indexed", "142 files")
    );
    out
}

fn default_playbook() -> WorkbenchStep[..16] {
    var out: WorkbenchStep[..16] = [];
    out.push(step_new("s1", "Reading Ryan's request", "user"));
    out.push(step_new("s2", "Reading budget-q4.xlsx", "files").with_file_id("budget"));
    out.push(step_new("s3", "Checking Marc's calendar next week", "calendar"));
    out.push(step_new("s4", "Verifying Q4 folder permissions", "drive"));
    out.push(step_new("s5", "Sending Q4 budget & Tuesday 2pm invite", "gmail"));
    out
}

// --- Main AgentWorkbench State Struct ---

struct AgentWorkbench {
    initialized: bool = false,
    id_buf: u8[..48] = [],
    title: u8[..80] = [],
    user: WorkbenchUser = WorkbenchUser {},
    agent: WorkbenchAgent = WorkbenchAgent {},
    files: WorkbenchFile[..16] = [],
    tools: WorkbenchTool[..16] = [],
    playbook: WorkbenchStep[..16] = [],
    use_custom_steps: bool = false,
    demo_phase: i64 = 1,
    phase_started: f64 = 0.0,
    boot_at: f64 = 0.0,
    has_reading_override: bool = false,
    reading_override: u8[..48] = [],
    has_done_override: bool = false,
    done_override: bool = false,
    live: bool = true,
    hovered_link: u8[..48] = [],
    inspected: WorkbenchTarget = WorkbenchTarget.None,
    last_target: WorkbenchTarget = WorkbenchTarget.None,
    measured_width: f32 = 804.0,
    last_vp_w: f32 = 0.0,
    loading: bool = false,
    empty: bool = false,
    event_log: AgentWorkbenchEvent[..32] = [],
}

fn id_str(wb: const AgentWorkbench&) -> const u8[:] {
    if wb.id_buf.len > 0 { return wb.id_buf; }
    "agent-workbench"
}

fn push_event(wb: AgentWorkbench&, ev: AgentWorkbenchEvent) {
    if wb.event_log.len >= MAX_EVENTS {
        var idx: i64 = 0;
        while idx + 1 < wb.event_log.len {
            wb.event_log[idx] = wb.event_log[idx + 1];
            idx += 1;
        }
        wb.event_log.resize(MAX_EVENTS - 1);
    }
    wb.event_log.push(ev);
}

fn init_workbench(wb: AgentWorkbench&, id: const u8[:]) {
    let clean_id = if id.len > 0 { id } else { "agent-workbench" };
    let now = kui_ui::now_secs();
    wb.initialized = true;
    wb.id_buf = buf48(clean_id);
    wb.title = buf80("Agent workbench");
    wb.user = default_user();
    wb.agent = default_agent();
    wb.files = default_files();
    wb.tools = default_tools();
    wb.playbook = default_playbook();
    wb.use_custom_steps = false;
    // Start on step index 1 ("Reading budget-q4.xlsx" running, "Reading Ryan's request" done)
    // matching the canonical KUI Pro stage snapshot.
    wb.demo_phase = 1;
    wb.phase_started = now;
    wb.boot_at = now;
    wb.has_reading_override = false;
    wb.reading_override.clear();
    wb.has_done_override = false;
    wb.done_override = false;
    wb.live = true;
    wb.hovered_link.clear();
    wb.inspected = WorkbenchTarget.None;
    wb.last_target = WorkbenchTarget.None;
    wb.measured_width = 804.0;
    wb.last_vp_w = 0.0;
    wb.loading = false;
    wb.empty = false;
    wb.event_log.clear();
}

fn populate_default_workbench(wb: AgentWorkbench&) {
    init_workbench(wb, "agent-workbench");
}

// --- Public Constructor & ALL 11 Rust Builders ---

fn new(id: const u8[:]) -> AgentWorkbench {
    var wb = AgentWorkbench {};
    init_workbench(wb, id);
    wb
}

fn with_title(wb: AgentWorkbench, title: const u8[:]) -> AgentWorkbench {
    var out = wb;
    out.title = buf80(title);
    out
}

fn with_user(wb: AgentWorkbench, user: WorkbenchUser) -> AgentWorkbench {
    var out = wb;
    out.user = user;
    out
}

fn with_agent(wb: AgentWorkbench, agent: WorkbenchAgent) -> AgentWorkbench {
    var out = wb;
    out.agent = agent;
    out
}

fn with_files(wb: AgentWorkbench, files: const WorkbenchFile[:]) -> AgentWorkbench {
    var out = wb;
    out.files.clear();
    let lim = min(files.len, MAX_FILES);
    var idx: i64 = 0;
    while idx < lim {
        out.files.push(files[idx]);
        idx += 1;
    }
    out
}

fn with_tools(wb: AgentWorkbench, tools: const WorkbenchTool[:]) -> AgentWorkbench {
    var out = wb;
    out.tools.clear();
    let lim = min(tools.len, MAX_TOOLS);
    var idx: i64 = 0;
    while idx < lim {
        out.tools.push(tools[idx]);
        idx += 1;
    }
    out
}

// Provide an explicit static or controlled step sequence (disables default playbook cycling unless `with_live(true)` is set).
fn with_steps(wb: AgentWorkbench, steps: const WorkbenchStep[:]) -> AgentWorkbench {
    var out = wb;
    out.playbook.clear();
    let lim = min(steps.len, MAX_STEPS);
    var idx: i64 = 0;
    while idx < lim {
        out.playbook.push(steps[idx]);
        idx += 1;
    }
    out.use_custom_steps = true;
    out.live = false;
    out
}

// Explicitly highlight one file id as currently being read (pass `active = false` or `""` to clear).
fn with_reading(wb: AgentWorkbench, file_id: const u8[:], active: bool = true) -> AgentWorkbench {
    var out = wb;
    if !active || file_id.len == 0 {
        out.has_reading_override = false;
        out.reading_override.clear();
    } else {
        out.has_reading_override = true;
        out.reading_override = buf48(file_id);
    }
    out
}

// Explicitly mark the workbench run as finished (`Done`).
fn with_done(wb: AgentWorkbench, done: bool) -> AgentWorkbench {
    var out = wb;
    out.has_done_override = true;
    out.done_override = done;
    if done {
        out.live = false;
    }
    out
}

// Enable or disable live step progression along the connectors.
fn with_live(wb: AgentWorkbench, live: bool) -> AgentWorkbench {
    var out = wb;
    out.live = live;
    out.phase_started = kui_ui::now_secs();
    out
}

// Toggle skeleton loading placeholder state.
fn with_loading(wb: AgentWorkbench, loading: bool) -> AgentWorkbench {
    var out = wb;
    out.loading = loading;
    out
}

// Toggle empty state presentation.
fn with_empty(wb: AgentWorkbench, empty: bool) -> AgentWorkbench {
    var out = wb;
    out.empty = empty;
    out
}

// --- Public Queries & Mutations (1:1 Rust Parity) ---

// Currently open info-card target, if any.
fn inspected_target(wb: const AgentWorkbench&) -> WorkbenchTarget {
    wb.inspected
}

// Whether the run is currently in the `Done` state.
fn is_done(wb: const AgentWorkbench&) -> bool {
    if wb.has_done_override {
        return wb.done_override;
    }
    if wb.use_custom_steps {
        if wb.playbook.len == 0 { return false; }
        var idx: i64 = 0;
        while idx < wb.playbook.len {
            if wb.playbook[idx].running { return false; }
            idx += 1;
        }
        return true;
    }
    wb.demo_phase >= wb.playbook.len
}

// Chronological steps up to the current execution point (oldest first).
fn active_steps(wb: const AgentWorkbench&) -> WorkbenchStep[..16] {
    var out: WorkbenchStep[..16] = [];
    if wb.use_custom_steps {
        let force_done = wb.has_done_override && wb.done_override;
        var idx: i64 = 0;
        while idx < wb.playbook.len {
            var copy = wb.playbook[idx];
            if force_done { copy.running = false; }
            out.push(copy);
            idx += 1;
        }
        return out;
    }
    let total = wb.playbook.len;
    if total == 0 { return out; }
    let done = wb.is_done();
    let upto = if done { total } else { min(wb.demo_phase + 1, total) };
    var idx: i64 = 0;
    while idx < upto {
        var copy = wb.playbook[idx];
        copy.running = !done && idx == wb.demo_phase;
        out.push(copy);
        idx += 1;
    }
    out
}

// Up to three most recent steps shown in the agent's work area (newest first).
fn visible_steps(wb: const AgentWorkbench&) -> WorkbenchStep[..3] {
    let steps = wb.active_steps();
    var out: WorkbenchStep[..3] = [];
    var idx = steps.len - 1;
    while idx >= 0 && out.len < 3 {
        out.push(steps[idx]);
        idx -= 1;
    }
    out
}

// Open or close (`WorkbenchTarget.None`) a card's detail popover.
fn inspect(wb: AgentWorkbench&, target: WorkbenchTarget) {
    let next = if target_eq(wb.inspected, target) {
        WorkbenchTarget.None
    } else {
        target
    };
    if !target_is_none(next) {
        wb.last_target = next;
    }
    wb.inspected = next;
    wb.push_event(AgentWorkbenchEvent.TargetInspected { target: next });
}

// Advance one step along the demo playbook (wrapping back after `Done`).
fn advance_demo_step(wb: AgentWorkbench&) {
    if wb.playbook.len == 0 { return; }
    wb.use_custom_steps = false;
    wb.has_done_override = false;
    let cycle_len = wb.playbook.len + 1;
    wb.demo_phase = (wb.demo_phase + 1) % cycle_len;
    wb.phase_started = kui_ui::now_secs();
    let step_id = if wb.demo_phase < wb.playbook.len {
        wb.playbook[wb.demo_phase].id
    } else {
        buf48("done")
    };
    wb.push_event(AgentWorkbenchEvent.StepAdvanced {
        index: wb.demo_phase,
        step_id: step_id,
    });
}

// Toggle live playback on or off.
fn set_live(wb: AgentWorkbench&, live: bool) {
    if wb.live != live {
        wb.live = live;
        wb.phase_started = kui_ui::now_secs();
        wb.push_event(AgentWorkbenchEvent.LiveToggled { live: live });
    }
}

// Reset the workbench to step 1 and close any open detail popover.
fn reset(wb: AgentWorkbench&) {
    wb.demo_phase = if wb.playbook.len > 1 { 1 } else { 0 };
    wb.phase_started = kui_ui::now_secs();
    wb.inspected = WorkbenchTarget.None;
    wb.has_done_override = false;
    wb.push_event(AgentWorkbenchEvent.Reset);
}

// Inspect pending typed events without draining.
fn events(wb: const AgentWorkbench&) -> const AgentWorkbenchEvent[:] {
    wb.event_log
}

// Drain and return all emitted `AgentWorkbenchEvent`s since the last drain.
fn drain_events(wb: AgentWorkbench&) -> AgentWorkbenchEvent[..32] {
    var out: AgentWorkbenchEvent[..32] = [];
    var idx: i64 = 0;
    while idx < wb.event_log.len {
        out.push(wb.event_log[idx]);
        idx += 1;
    }
    wb.event_log.clear();
    out
}

// --- Localization Helper (Exact Rust `localize_default` Parity) ---

fn is_chinese_ui(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn localize_default(ui: const kui_ui::Ui&, raw: const u8[:]) -> const u8[:] {
    if !is_chinese_ui(ui) { return raw; }
    if bytes_eq(raw, "Assistant") { return "智能助手"; }
    if bytes_eq(raw, "Works in your Google account") { return "运行于你的 Google 账户"; }
    if bytes_eq(raw, "Find 30 minutes with Marc next week and send him the Q4 budget before we meet.") {
        return "下周帮我约 Marc 聊 30 分钟，并在会前把 Q4 预算表发给他。";
    }
    if bytes_eq(raw, "Reading Ryan's request") { return "正在阅读 Ryan 的请求"; }
    if bytes_eq(raw, "Reading budget-q4.xlsx") { return "正在读取 budget-q4.xlsx"; }
    if bytes_eq(raw, "Checking Marc's calendar next week") { return "正在查询 Marc 下周的日历空档"; }
    if bytes_eq(raw, "Verifying Q4 folder permissions") { return "正在核对 Q4 文件夹访问权限"; }
    if bytes_eq(raw, "Sending Q4 budget & Tuesday 2pm invite") { return "正在发送 Q4 预算与周二 14:00 邀请"; }
    if bytes_eq(raw, "Read & send · ryan@lumen.co") { return "读取与发送 · ryan@lumen.co"; }
    if bytes_eq(raw, "Read & book · Work") { return "读取与预订 · 工作日历"; }
    if bytes_eq(raw, "Read · Q4 planning") { return "只读 · Q4 规划目录"; }
    if bytes_eq(raw, "Sent the weekly digest") { return "已发送每周摘要邮件"; }
    if bytes_eq(raw, "Moved the design review") { return "已调整设计评审时间"; }
    if bytes_eq(raw, "Found the Q3 report") { return "已找到 Q3 季度报告"; }
    if bytes_eq(raw, "2h ago") { return "2 小时前"; }
    if bytes_eq(raw, "Yesterday") { return "昨天"; }
    if bytes_eq(raw, "Mon") { return "周一"; }
    if bytes_eq(raw, "6 pages") { return "6 页"; }
    if bytes_eq(raw, "12 pages") { return "12 页"; }
    raw
}

// --- Visual Primitives, Artwork, Spinners & Connectors ---

fn pro_card_shadow_token(dark: bool) -> kgpui::BoxShadow {
    if dark {
        return kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0);
    }
    kui_ui::box_shadow(kgpui::black().opacity(0.045), kui_ui::point(0.0, 4.0), 12.0, -2.0)
}

fn align_self_start(el: kui_ui::El) -> kui_ui::El {
    el.ui.nodes[el.idx].style.align_self = kui_ui::Align.Start;
    el.ui.nodes[el.idx].style.has_align_self = true;
    el
}

fn mac_folder_icon(ui: kui_ui::Ui&, w_px: f32, h_px: f32) -> kui_ui::El {
    kui_ui::svg_el(ui, MAC_FOLDER_SVG, w_px, 32.0, kgpui::white()).w(w_px).h(h_px).flex_none()
}

fn file_icon(ui: kui_ui::Ui&, name: const u8[:], side: f32, muted: kgpui::Hsla) -> kui_ui::El {
    if ends_with_ci(name, ".xlsx") || ends_with_ci(name, ".xls") || ends_with_ci(name, ".csv") {
        return kui_ui::svg_el(ui, EXCEL_FILE_SVG, side, 32.0, muted);
    }
    if ends_with_ci(name, ".docx") || ends_with_ci(name, ".doc") {
        return kui_ui::svg_el(ui, WORD_FILE_SVG, side, 32.0, muted);
    }
    if ends_with_ci(name, ".pdf") {
        return kui_ui::svg_el(ui, PDF_FILE_SVG, side, 24.0, muted);
    }
    kui::pro_icon(ui, kui::ProIcon.PageDoc, side, muted)
}

// Derive deterministic agent avatar seed from `agent.id` and optional Model fact (never hardcoded!).
fn agent_avatar_seed(agent: const WorkbenchAgent&) -> u8[..96] {
    let _, id_has_brand = kui::infer_agent_brand(agent.id);
    if id_has_brand {
        return buf96(agent.id);
    }
    var idx: i64 = 0;
    while idx < agent.details.len {
        let _, val_has_brand = kui::infer_agent_brand(agent.details[idx].value);
        if val_has_brand {
            return buf96(str(agent.id, " ", agent.details[idx].value));
        }
        idx += 1;
    }
    buf96(agent.id)
}

fn spinning_arc(
    ui: kui_ui::Ui&,
    side: f32,
    stroke: f32,
    color: kgpui::Hsla,
    elapsed_s: f32,
    spin: bool,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let cx = side * 0.5;
    let cy = side * 0.5;
    let r = (side - stroke) * 0.5;
    if r > 1.0 {
        let angle: f32 = if spin {
            (elapsed_s / 0.85) * TAU
        } else {
            -PI * 0.5
        };
        var ring = kui_ui::PathBuilder { .. };
        let ring_steps: i64 = 24;
        var ri: i64 = 0;
        while ri <= ring_steps {
            let a = ((ri as f32) / ring_steps) * TAU;
            let pt = kui_ui::point(cx + r * cos(a), cy + r * sin(a));
            if ri == 0 { ring.move_to(pt); } else { ring.line_to(pt); }
            ri += 1;
        }
        ring.stroke_into(dl, stroke, color.opacity(0.25), false);

        var arc = kui_ui::PathBuilder { .. };
        let arc_steps: i64 = 8;
        var ai: i64 = 0;
        while ai <= arc_steps {
            let a = angle + (ai / 8.0) * (PI * 0.5);
            let pt = kui_ui::point(cx + r * cos(a), cy + r * sin(a));
            if ai == 0 { arc.move_to(pt); } else { arc.line_to(pt); }
            ai += 1;
        }
        arc.stroke_into(dl, stroke, color, true);
    }
    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

fn paint_hollow_port(
    dl: kui_ui::DrawList&,
    px: f32,
    py: f32,
    active: bool,
    card_bg: kgpui::Hsla,
    blue: kgpui::Hsla,
) {
    let r: f32 = 3.25;
    let stroke_col = if active { blue } else { blue.opacity(0.42) };
    var fill_pb = kui_ui::PathBuilder { .. };
    fill_pb.add_circle(px, py, r, 16);
    fill_pb.fill_into(dl, card_bg);
    var ring_pb = kui_ui::PathBuilder { .. };
    ring_pb.add_circle(px, py, r, 16);
    ring_pb.stroke_into(dl, 1.5, stroke_col, true);
}

// Orthogonal rounded connector (`p0 -> elbow -> p1` or S-bend) matching Rust `pro_connector_pulse`.
fn paint_connector_pulse(
    dl: kui_ui::DrawList&,
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    radius: f32,
    vertical_first: bool,
    base_color: kgpui::Hsla,
    pulse_color: kgpui::Hsla,
    has_pulse: bool,
    pulse_prog: f32,
    stroke_w: f32,
) {
    var pts: kgpui::Point[>..] = [];
    let steps: i64 = 40;
    if vertical_first {
        let ym = (y0 + y1) * 0.5;
        let dx = x1 - x0;
        let dy1 = ym - y0;
        let dy2 = y1 - ym;
        let r = max(0.0, min(radius, min(abs(dx) * 0.5, min(abs(dy1), abs(dy2)))));
        if r < 1.0 || abs(dx) < 1.0 {
            var si: i64 = 0;
            while si <= steps {
                let t = (si as f32) / steps;
                pts.push(kui_ui::point(x0 + dx * t, y0 + (y1 - y0) * t));
                si += 1;
            }
        } else {
            let sx: f32 = if dx >= 0.0 { 1.0 } else { -1.0 };
            let sy1: f32 = if dy1 >= 0.0 { 1.0 } else { -1.0 };
            let sy2: f32 = if dy2 >= 0.0 { 1.0 } else { -1.0 };
            let bx = x0;
            let by = ym - sy1 * r;
            let c1x = x0;
            let c1y = ym;
            let dxp = x0 + sx * r;
            let dyp = ym;
            let exp = x1 - sx * r;
            let eyp = ym;
            let c2x = x1;
            let c2y = ym;
            let fx = x1;
            let fy = ym + sy2 * r;
            pts.push(kui_ui::point(x0, y0));
            pts.push(kui_ui::point(bx, by));
            var k1: i64 = 1;
            while k1 <= 8 {
                let u = (k1 as f32) / 8.0;
                let inv = 1.0 - u;
                pts.push(kui_ui::point(
                    inv * inv * bx + 2.0 * inv * u * c1x + u * u * dxp,
                    inv * inv * by + 2.0 * inv * u * c1y + u * u * dyp,
                ));
                k1 += 1;
            }
            var k2: i64 = 1;
            while k2 <= 10 {
                let u = (k2 as f32) / 10.0;
                pts.push(kui_ui::point(dxp + (exp - dxp) * u, ym));
                k2 += 1;
            }
            var k3: i64 = 1;
            while k3 <= 8 {
                let u = (k3 as f32) / 8.0;
                let inv = 1.0 - u;
                pts.push(kui_ui::point(
                    inv * inv * exp + 2.0 * inv * u * c2x + u * u * fx,
                    inv * inv * eyp + 2.0 * inv * u * c2y + u * u * fy,
                ));
                k3 += 1;
            }
            pts.push(kui_ui::point(x1, y1));
        }
    } else {
        let xm = (x0 + x1) * 0.5;
        let dy = y1 - y0;
        let dx1 = xm - x0;
        let dx2 = x1 - xm;
        let r = max(0.0, min(radius, min(abs(dy) * 0.5, min(abs(dx1), abs(dx2)))));
        if r < 1.0 || abs(dy) < 1.0 {
            var si: i64 = 0;
            while si <= steps {
                let t = (si as f32) / steps;
                pts.push(kui_ui::point(x0 + (x1 - x0) * t, y0 + dy * t));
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
            let exp = xm;
            let eyp = y1 - sy * r;
            let c2x = xm;
            let c2y = y1;
            let fx = xm + sx2 * r;
            let fy = y1;
            pts.push(kui_ui::point(x0, y0));
            pts.push(kui_ui::point(bx, by));
            var k1: i64 = 1;
            while k1 <= 8 {
                let u = (k1 as f32) / 8.0;
                let inv = 1.0 - u;
                pts.push(kui_ui::point(
                    inv * inv * bx + 2.0 * inv * u * c1x + u * u * dxp,
                    inv * inv * by + 2.0 * inv * u * c1y + u * u * dyp,
                ));
                k1 += 1;
            }
            var k2: i64 = 1;
            while k2 <= 10 {
                let u = (k2 as f32) / 10.0;
                pts.push(kui_ui::point(xm, dyp + (eyp - dyp) * u));
                k2 += 1;
            }
            var k3: i64 = 1;
            while k3 <= 8 {
                let u = (k3 as f32) / 8.0;
                let inv = 1.0 - u;
                pts.push(kui_ui::point(
                    inv * inv * exp + 2.0 * inv * u * c2x + u * u * fx,
                    inv * inv * eyp + 2.0 * inv * u * c2y + u * u * fy,
                ));
                k3 += 1;
            }
            pts.push(kui_ui::point(x1, y1));
        }
    }

    if pts.len < 2 { return; }
    var base_pb = kui_ui::PathBuilder { .. };
    var pi: i64 = 0;
    while pi < pts.len {
        if pi == 0 { base_pb.move_to(pts[pi]); } else { base_pb.line_to(pts[pi]); }
        pi += 1;
    }
    base_pb.stroke_into(dl, stroke_w, base_color, false);

    if has_pulse {
        let prog = kui_ui::clamp01(pulse_prog);
        let seg_total = (pts.len - 1) as f32;
        let head = prog * seg_total;
        let span = max(3.0, seg_total * 0.24);
        var seg = kui_ui::PathBuilder { .. };
        var si: i64 = 0;
        while si < pts.len - 1 {
            let mid = (si as f32) + 0.5;
            let dist = abs(mid - head);
            if dist <= span {
                let falloff = kui_ui::clamp01(1.0 - dist / span);
                let alpha = falloff * falloff;
                seg.reset();
                seg.move_to(pts[si]);
                seg.line_to(pts[si + 1]);
                seg.stroke_into(dl, stroke_w + 0.6 * alpha, pulse_color.opacity(alpha), false);
            }
            si += 1;
        }
    }
}

fn build_tactile_surface(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    radius: f32,
    rest_bg: kgpui::Hsla,
    hover_bg: kgpui::Hsla,
    rest_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    is_hov: bool,
    selected: bool,
    expanded_flag: bool,
    with_shadow: bool,
    content: kui_ui::El,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), is_hov);
    let prs = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let sel_t = kui::pro_phase(ui, eid_key(eid, "sel"), selected, 0.20, 0.20);
    let bg_c = kui::pro_mix_color(rest_bg, hover_bg, max(hov, sel_t * 0.65));
    let bdr_c = kui::pro_mix_color(rest_border, hover_border, max(hov, sel_t));
    let dy: f32 = if rm { 0.0 } else { 0.5 * prs };

    var btn = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .selected(selected)
        .expanded(expanded_flag)
        .tab_index(0)
        .w_full()
        .relative()
        .rounded(radius)
        .bg(bg_c)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(kui_ui::div(ui).relative().top(dy).w_full().child(content));
    if bdr_c.a > 0.001 {
        btn = btn.border_1().border_color(bdr_c);
    }
    if with_shadow {
        btn = btn.shadow(pro_card_shadow_token(p.dark));
    }
    btn
}

fn build_tactile_icon_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    icon: kui::ProIcon,
    side: f32,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let prs = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let face_bg = kui::pro_mix_color(kgpui::transparent_black(), p.hover, hov);
    let fg = kui::pro_mix_color(p.muted, p.ink, hov * 0.75);
    let base_icon = max(12.0, min(16.0, round(side * 0.56)));
    let icon_px: f32 = if rm { base_icon } else { base_icon * (1.0 - 0.10 * prs) };

    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .size(side)
        .flex_none()
        .rounded(7.0)
        .bg(face_bg)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui::pro_icon(ui, icon, icon_px, fg))
}

// --- Lookup & Step Query Helpers (Zero Hardcoded Indices) ---

fn find_file_idx(files: const WorkbenchFile[:], fid: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < files.len {
        if bytes_eq(files[idx].id, fid) { return idx; }
        idx += 1;
    }
    -1
}

fn find_tool_idx(tools: const WorkbenchTool[:], tid: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < tools.len {
        if bytes_eq(tools[idx].id, tid) { return idx; }
        idx += 1;
    }
    -1
}

fn find_running_step_idx(steps: const WorkbenchStep[:], done: bool) -> i64 {
    if done { return -1; }
    var idx: i64 = 0;
    while idx < steps.len {
        if steps[idx].running { return idx; }
        idx += 1;
    }
    -1
}

fn has_used_file_strict(steps: const WorkbenchStep[:], fid: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < steps.len {
        if !steps[idx].running && steps[idx].has_file_id && bytes_eq(steps[idx].file_id, fid) {
            return true;
        }
        idx += 1;
    }
    false
}

fn has_used_file_popover(steps: const WorkbenchStep[:], fid: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < steps.len {
        if !steps[idx].running {
            if (steps[idx].has_file_id && bytes_eq(steps[idx].file_id, fid)) || bytes_eq(steps[idx].at, "files") {
                return true;
            }
        }
        idx += 1;
    }
    false
}

fn is_reading_file_step(steps: const WorkbenchStep[:], fid: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < steps.len {
        if steps[idx].running && steps[idx].has_file_id && bytes_eq(steps[idx].file_id, fid) {
            return true;
        }
        idx += 1;
    }
    false
}

fn has_used_tool(steps: const WorkbenchStep[:], tid: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < steps.len {
        if !steps[idx].running && bytes_eq(steps[idx].at, tid) {
            return true;
        }
        idx += 1;
    }
    false
}

fn has_running_tool(steps: const WorkbenchStep[:], tid: const u8[:], done: bool) -> bool {
    if done { return false; }
    var idx: i64 = 0;
    while idx < steps.len {
        if steps[idx].running && bytes_eq(steps[idx].at, tid) {
            return true;
        }
        idx += 1;
    }
    false
}

fn extra_tools_match_active(tools: const WorkbenchTool[:], start_idx: i64, active_at: const u8[:]) -> bool {
    if active_at.len == 0 { return false; }
    var idx = start_idx;
    while idx < tools.len {
        if bytes_eq(tools[idx].id, active_at) { return true; }
        idx += 1;
    }
    false
}

fn tool_trailing_artwork(ui: kui_ui::Ui&, app: const u8[:], side: f32, p: kui::ProPalette) -> kui_ui::El, bool {
    let artwork = kui::pro_app_artwork(app);
    if artwork.len > 0 {
        return kui_ui::svg_el(ui, artwork, side, 24.0, p.ink), true;
    }
    let bm, has_bm = kui::infer_app_brand(app);
    if has_bm {
        return kui::brand_mark_el(ui, bm, side, p.ink), true;
    }
    return kui_ui::div(ui), false;
}

// --- Interaction Dispatch Helpers (Loop-Safe, libtcc -O2 Safe) ---

fn check_file_row_clicks(
    wb: AgentWorkbench&,
    ui: const kui_ui::Ui&,
    base: u64,
    files: const WorkbenchFile[:],
    max_rows: i64,
) -> bool {
    var idx: i64 = 0;
    while idx < max_rows && idx < files.len {
        if ui.was_clicked(file_row_eid(base, files[idx].id)) {
            wb.inspect(target_file(files[idx].id));
            return true;
        }
        idx += 1;
    }
    false
}

fn check_tool_card_clicks(
    wb: AgentWorkbench&,
    ui: const kui_ui::Ui&,
    base: u64,
    tools: const WorkbenchTool[:],
    shown_count: i64,
) -> bool {
    var idx: i64 = 0;
    while idx < shown_count && idx < tools.len {
        if ui.was_clicked(tool_hit_eid(base, tools[idx].id)) {
            wb.inspect(target_tool(tools[idx].id));
            return true;
        }
        idx += 1;
    }
    false
}

fn point_in_any_trigger(
    ui: kui_ui::Ui&,
    base: u64,
    pt: kgpui::Point,
    files: const WorkbenchFile[:],
    max_file_rows: i64,
    tools: const WorkbenchTool[:],
    shown_tool_count: i64,
) -> bool {
    let ab = ui.bounds_of(agent_hit_eid(base));
    if ab.size.width > 1.0 && ab.contains(pt) { return true; }
    var fi: i64 = 0;
    while fi < max_file_rows && fi < files.len {
        let fb = ui.bounds_of(file_row_eid(base, files[fi].id));
        if fb.size.width > 1.0 && fb.contains(pt) { return true; }
        fi += 1;
    }
    var ti: i64 = 0;
    while ti < shown_tool_count && ti < tools.len {
        let tb = ui.bounds_of(tool_hit_eid(base, tools[ti].id));
        if tb.size.width > 1.0 && tb.contains(pt) { return true; }
        ti += 1;
    }
    false
}

fn check_outside_dismiss(
    wb: AgentWorkbench&,
    ui: kui_ui::Ui&,
    base: u64,
    files: const WorkbenchFile[:],
    max_file_rows: i64,
    tools: const WorkbenchTool[:],
    shown_tool_count: i64,
) -> bool {
    let pop_b = ui.bounds_of(info_pop_eid(base));
    if pop_b.size.width > 1.0 && pop_b.size.height > 1.0 {
        var ev_i: i64 = 0;
        while ev_i < ui.events.len {
            let ev = ui.events[ev_i];
            if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 {
                let pt = kui_ui::point(ev.x, ev.y);
                if !pop_b.contains(pt) && !point_in_any_trigger(ui, base, pt, files, max_file_rows, tools, shown_tool_count) {
                    wb.inspect(WorkbenchTarget.None);
                    return true;
                }
            }
            ev_i += 1;
        }
    } else {
        if ui.was_clicked(base) || ui.was_clicked(stage_eid(base)) || ui.was_clicked(user_card_eid(base)) || ui.was_clicked(files_card_eid(base)) {
            wb.inspect(WorkbenchTarget.None);
            return true;
        }
    }
    false
}

fn detect_hovered_link(
    ui: const kui_ui::Ui&,
    base: u64,
    files: const WorkbenchFile[:],
    max_file_rows: i64,
    tools: const WorkbenchTool[:],
    shown_tool_count: i64,
) -> u8[..48] {
    if ui.is_hovered(user_card_eid(base)) {
        return buf48("user");
    }
    if ui.is_hovered(agent_hit_eid(base)) || ui.is_hovered(work_log_eid(base)) {
        return buf48("agent");
    }
    if ui.is_hovered(files_card_eid(base)) {
        return buf48("files");
    }
    var fi: i64 = 0;
    while fi < max_file_rows && fi < files.len {
        if ui.is_hovered(file_row_eid(base, files[fi].id)) {
            return buf48("files");
        }
        fi += 1;
    }
    var ti: i64 = 0;
    while ti < shown_tool_count && ti < tools.len {
        if ui.is_hovered(tool_hit_eid(base, tools[ti].id)) {
            return tools[ti].id;
        }
        ti += 1;
    }
    var empty_buf: u8[..48] = [];
    empty_buf
}

// --- Loop-Safe Extracted UI Builders (libtcc -O2 Safe) ---

fn build_skel_bar(ui: kui_ui::Ui&, h_px: f32, radius: f32, phase: f32, stacked: bool, p: kui::ProPalette, rm: bool) -> kui_ui::El {
    let pulse: f32 = if rm {
        0.55
    } else {
        (0.42 + 0.26 * abs(sin((phase as f64) * TAU))) as f32
    };
    var bar = kui_ui::div(ui).h(h_px).rounded(radius).bg(p.chip_hover.opacity(pulse));
    if stacked {
        bar = bar.w_full();
    } else {
        bar = bar.flex_1().min_w_0();
    }
    bar
}

fn build_loading_state(
    ui: kui_ui::Ui&,
    base: u64,
    boot_at: f64,
    stacked: bool,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let phase = ((kui_ui::now_secs() - boot_at) as f32) * 0.9;
    if !rm { ui.request_animation_frame(); }

    var row1 = kui_ui::div(ui).w_full();
    if stacked {
        row1 = row1.flex_col().gap(12.0);
    } else {
        row1 = row1.flex_row().gap(24.0);
    }
    row1 = row1
        .child(build_skel_bar(ui, 148.0, 12.0, phase, stacked, p, rm))
        .child(build_skel_bar(ui, 148.0, 12.0, phase + 0.15, stacked, p, rm))
        .child(build_skel_bar(ui, 148.0, 12.0, phase + 0.30, stacked, p, rm));

    var row2 = kui_ui::div(ui).w_full();
    if stacked {
        row2 = row2.flex_col().gap(12.0);
    } else {
        row2 = row2.flex_row().gap(16.0);
    }
    row2 = row2
        .child(build_skel_bar(ui, 84.0, 12.0, phase + 0.10, stacked, p, rm))
        .child(build_skel_bar(ui, 84.0, 12.0, phase + 0.25, stacked, p, rm))
        .child(build_skel_bar(ui, 84.0, 12.0, phase + 0.40, stacked, p, rm));

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .py_pad(16.0)
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .id_u64(stage_eid(base))
                .w_full()
                .max_w(1080.0)
                .flex_col()
                .gap(if stacked { 12.0 } else { 28.0 })
                .child(row1)
                .child(row2)
        )
}

fn build_empty_state(
    ui: kui_ui::Ui&,
    base: u64,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let title = kui::tr(ui, "No active workbench", "暂无活动工作台");
    let desc = kui::tr(
        ui,
        "Attach files or connect tools to see this agent's live request flow.",
        "附加文件或连接工具后即可查看智能体的实时工作轨迹。",
    );
    let btn_lbl = kui::tr(ui, "Load sample run", "加载示例运行");
    let action_eid = restore_demo_eid(base);
    let hov = kui::pro_snappy(ui, eid_key(action_eid, "hov"), ui.is_hovered(action_eid));
    let prs = kui::pro_snappy(ui, eid_key(action_eid, "prs"), ui.control_pressed(action_eid));
    let btn_bg = kui::pro_mix_color(p.card, p.chip_hover, hov);
    let dy: f32 = if rm { 0.0 } else { 0.5 * prs };

    let action_btn = kui_ui::div(ui)
        .id_u64(action_eid)
        .role(kgpui::Role.Button)
        .aria_label(btn_lbl)
        .tab_index(0)
        .h(32.0)
        .px_pad(12.0)
        .flex_none()
        .rounded(7.0)
        .bg(btn_bg)
        .border_1()
        .border_color(p.line_strong)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, btn_lbl)
                .relative()
                .top(dy)
                .text_size(13.0)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap()
        );

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .py_pad(16.0)
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .id_u64(stage_eid(base))
                .w_full()
                .max_w(1080.0)
                .rounded(12.0)
                .bg(p.panel)
                .border_1()
                .border_color(p.line)
                .p(28.0)
                .flex_col()
                .items_center()
                .justify_center()
                .gap(10.0)
                .child(
                    kui_ui::div(ui)
                        .size(40.0)
                        .rounded(kui::surface_radius())
                        .bg(p.subtle)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui::pro_icon(ui, kui::ProIcon.Sparkles, 20.0, p.muted))
                )
                .child(kui_ui::text_el(ui, title).text_size(14.0).font_medium().text_color(p.ink))
                .child(kui_ui::text_el(ui, desc).text_size(13.0).text_color(p.muted).text_center())
                .child(kui_ui::div(ui).pt(4.0).child(action_btn))
        )
}

fn build_popover_facts(
    ui: kui_ui::Ui&,
    facts: const WorkbenchFact[:],
    fill_bg: kgpui::Hsla,
    edge_col: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var box = kui_ui::div(ui)
        .w_full()
        .px_pad(10.0)
        .py_pad(4.0)
        .rounded(8.0)
        .bg(fill_bg)
        .border_1()
        .border_color(edge_col)
        .flex_col();
    var idx: i64 = 0;
    while idx < facts.len {
        let fc = facts[idx];
        box = box.child(
            kui_ui::div(ui)
                .w_full()
                .h(24.0)
                .flex_row()
                .items_center()
                .justify_between()
                .gap(12.0)
                .child(kui_ui::text_el(ui, fc.label).flex_none().text_size(12.0).text_color(p.muted).whitespace_nowrap())
                .child(kui_ui::text_el(ui, fc.value).min_w_0().truncate().text_size(12.0).text_color(p.ink))
        );
        idx += 1;
    }
    box
}

fn build_popover_steps(
    ui: kui_ui::Ui&,
    base: u64,
    matching: const WorkbenchStep[:],
    done: bool,
    elapsed_s: f32,
    blue_fg: kgpui::Hsla,
    ok_fg: kgpui::Hsla,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    var run_list = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .gap(2.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "For this request", "本次请求记录"))
                .text_size(11.5)
                .font_medium()
                .text_color(p.muted)
        );
    if matching.len == 0 {
        run_list = run_list.child(
            kui_ui::div(ui)
                .w_full()
                .h(22.0)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Not touched yet in this run", "本次运行尚未调用"))
                        .text_size(12.0)
                        .text_color(p.muted)
                )
        );
        return run_list;
    }
    let lim = min(matching.len, 4);
    var idx: i64 = 0;
    while idx < lim {
        let stp = matching[idx];
        let is_live = stp.running && !done;
        let mark_el = if is_live {
            spinning_arc(ui, 11.0, 1.5, blue_fg, elapsed_s, !rm)
        } else {
            kui::pro_check_draw(ui, eid_key(eid_key(base, "wb-pop-chk-"), stp.id), true, 12.0, false, ok_fg)
        };
        run_list = run_list.child(
            kui_ui::div(ui)
                .w_full()
                .h(22.0)
                .flex_row()
                .items_center()
                .gap(7.0)
                .child(mark_el)
                .child(
                    kui_ui::text_el(ui, localize_default(ui, stp.text))
                        .flex_1()
                        .min_w_0()
                        .truncate()
                        .text_size(12.0)
                        .text_color(if is_live { p.ink } else { p.text })
                )
        );
        idx += 1;
    }
    run_list
}

fn collect_matching_steps(
    target: WorkbenchTarget,
    steps: const WorkbenchStep[:],
) -> WorkbenchStep[..16] {
    var out: WorkbenchStep[..16] = [];
    match target {
        Agent => {
            var ri = steps.len - 1;
            while ri >= 0 {
                out.push(steps[ri]);
                ri -= 1;
            }
        },
        File f => {
            var idx: i64 = 0;
            while idx < steps.len {
                if (steps[idx].has_file_id && bytes_eq(steps[idx].file_id, f.id)) || bytes_eq(steps[idx].at, "files") {
                    out.push(steps[idx]);
                }
                idx += 1;
            }
        },
        Tool tl => {
            var idx: i64 = 0;
            while idx < steps.len {
                if bytes_eq(steps[idx].at, tl.id) {
                    out.push(steps[idx]);
                }
                idx += 1;
            }
        },
        None => {},
    }
    out
}

fn build_popover_card(
    ui: kui_ui::Ui&,
    wb: const AgentWorkbench&,
    base: u64,
    target: WorkbenchTarget,
    amount: f32,
    steps: const WorkbenchStep[:],
    done: bool,
    elapsed_s: f32,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let pop_bg = if p.dark { kui_ui::rgb(0x232326) } else { kui_ui::rgb(0xffffff) };
    let fill_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.04) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.03) };
    let edge_col = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.08) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.08) };
    let blue_fg = if p.dark { kui_ui::rgb(0x8ab4ff) } else { kui_ui::rgb(0x0060e2) };
    let blue_bg = if p.dark { kgpui::hsla(218.0 / 360.0, 1.0, 0.65, 0.12) } else { kgpui::hsla(215.0 / 360.0, 1.0, 0.44, 0.07) };
    let ok_fg = p.green_ink;
    let ok_bg = p.green_soft;

    var head_icon = kui_ui::div(ui).size(26.0).flex_none();
    var title_buf: u8[..96] = [];
    var sub_buf: u8[..128] = [];
    var badge_txt: const u8[:] = "";
    var badge_bg = p.chip;
    var badge_fg = p.text;
    var facts: WorkbenchFact[..6] = [];

    match target {
        Agent => {
            let working = find_running_step_idx(steps, done) >= 0;
            let mark_col = if p.dark { kui_ui::rgba(0x4d8dffda) } else { kui_ui::rgba(0x0060e2c7) };
            let seed = agent_avatar_seed(wb.agent);
            head_icon = kui::agent_avatar(ui, seed, 26.0, mark_col, working);
            title_buf = buf96(localize_default(ui, wb.agent.name));
            sub_buf = buf128(localize_default(ui, wb.agent.subtitle));
            if done {
                badge_txt = kui::tr(ui, "Done", "已完成");
                badge_bg = ok_bg;
                badge_fg = ok_fg;
            } else if working {
                badge_txt = kui::tr(ui, "Working", "运行中");
                badge_bg = blue_bg;
                badge_fg = blue_fg;
            } else {
                badge_txt = kui::tr(ui, "Ready", "就绪");
                badge_bg = p.chip;
                badge_fg = p.text;
            }
            facts = wb.agent.details;
        },
        File f => {
            let fidx = find_file_idx(wb.files, f.id);
            let fl = if fidx >= 0 { wb.files[fidx] } else { file_new(f.id, f.id, "") };
            let reading_now = (wb.has_reading_override && bytes_eq(wb.reading_override, f.id))
                || is_reading_file_step(steps, f.id);
            let used = has_used_file_popover(steps, f.id);
            head_icon = kui_ui::div(ui)
                .size(26.0)
                .flex_none()
                .rounded(7.0)
                .bg(p.logo_tile)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .justify_center()
                .child(file_icon(ui, fl.name, 15.0, p.muted));
            title_buf = buf96(fl.name);
            sub_buf = buf128(localize_default(ui, fl.meta));
            if reading_now {
                badge_txt = kui::tr(ui, "Reading", "读取中");
                badge_bg = blue_bg;
                badge_fg = blue_fg;
            } else if used {
                badge_txt = kui::tr(ui, "Read", "已读取");
                badge_bg = ok_bg;
                badge_fg = ok_fg;
            } else {
                badge_txt = kui::tr(ui, "Attached", "已附加");
                badge_bg = p.chip;
                badge_fg = p.text;
            }
            facts = fl.details;
        },
        Tool tl_ref => {
            let tidx = find_tool_idx(wb.tools, tl_ref.id);
            let tl = if tidx >= 0 { wb.tools[tidx] } else { tool_new(tl_ref.id, tl_ref.id, "") };
            let calling = has_running_tool(steps, tl_ref.id, done);
            let used = has_used_tool(steps, tl_ref.id);
            head_icon = kui::pro_app_tile(ui, tl.app, 26.0);
            title_buf = buf96(tl.name);
            sub_buf = buf128(localize_default(ui, tl.scope));
            if calling {
                badge_txt = kui::tr(ui, "Calling", "调用中");
                badge_bg = blue_bg;
                badge_fg = blue_fg;
            } else if used {
                badge_txt = kui::tr(ui, "Used", "已使用");
                badge_bg = ok_bg;
                badge_fg = ok_fg;
            } else {
                badge_txt = kui::tr(ui, "Ready", "就绪");
                badge_bg = p.chip;
                badge_fg = p.text;
            }
            facts = tl.details;
        },
        None => {},
    }

    let matching = collect_matching_steps(target, steps);
    let run_list = build_popover_steps(ui, base, matching, done, elapsed_s, blue_fg, ok_fg, p, rm);

    var title_col = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_col()
        .child(
            kui_ui::text_el(ui, title_buf)
                .text_size(13.0)
                .line_height(16.0)
                .font_medium()
                .text_color(p.strong)
                .truncate()
        );
    if sub_buf.len > 0 {
        title_col = title_col.child(
            kui_ui::text_el(ui, sub_buf)
                .text_size(12.0)
                .line_height(16.0)
                .text_color(p.muted)
                .truncate()
        );
    }

    let badge_el = kui_ui::div(ui)
        .h(18.0)
        .px_pad(6.0)
        .flex_none()
        .rounded(5.0)
        .bg(badge_bg)
        .flex_row()
        .items_center()
        .child(kui_ui::text_el(ui, badge_txt).text_size(11.0).font_medium().text_color(badge_fg).whitespace_nowrap());

    let close_btn = build_tactile_icon_btn(
        ui,
        pop_close_eid(base),
        kui::tr(ui, "Close details", "关闭详情"),
        kui::ProIcon.Close,
        24.0,
        p,
        rm,
    );

    let header = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .gap(9.0)
        .min_w_0()
        .child(head_icon)
        .child(title_col)
        .child(badge_el)
        .child(close_btn);

    var card = kui_ui::div(ui)
        .id_u64(info_pop_eid(base))
        .role(kgpui::Role.Group)
        .w_full()
        .p(12.0)
        .rounded(12.0)
        .bg(pop_bg)
        .border_1()
        .border_color(p.line_strong)
        .shadow_lg()
        .opacity(amount)
        .flex_col()
        .gap(10.0)
        .child(header);
    if facts.len > 0 {
        card = card.child(build_popover_facts(ui, facts, fill_bg, edge_col, p));
    }
    card.child(run_list)
}

fn build_work_log(
    ui: kui_ui::Ui&,
    base: u64,
    steps_count: i64,
    vis_steps: const WorkbenchStep[:],
    tools: const WorkbenchTool[:],
    done: bool,
    elapsed_s: f32,
    fill_bg: kgpui::Hsla,
    edge_col: kgpui::Hsla,
    blue: kgpui::Hsla,
    ok_fg: kgpui::Hsla,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    var work_box = kui_ui::div(ui)
        .id_u64(work_log_eid(base))
        .role(kgpui::Role.Status)
        .w_full()
        .px_pad(10.0)
        .py_pad(6.0)
        .rounded(8.0)
        .bg(fill_bg)
        .border_1()
        .border_color(edge_col)
        .flex_col();

    var slot: i64 = 0;
    while slot < 3 {
        if steps_count == 0 && slot == 0 {
            work_box = work_box.child(
                kui_ui::div(ui)
                    .w_full()
                    .h(24.0)
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Waiting for a request", "等待新请求"))
                            .text_size(13.0)
                            .text_color(p.muted)
                    )
            );
        } else if slot < vis_steps.len {
            let stp = vis_steps[slot];
            let row_live = stp.running && !done;
            let step_label = localize_default(ui, stp.text);
            let leading_mark = if row_live {
                spinning_arc(ui, 12.0, 1.6, blue, elapsed_s, !rm)
            } else {
                kui::pro_check_draw(ui, eid_key(eid_key(base, "wb-step-chk-"), stp.id), true, 12.0, false, ok_fg)
            };
            let label_el = if row_live {
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .h(20.0)
                    .overflow_hidden()
                    .flex_row()
                    .items_center()
                    .child(kui::pro_shimmer_text(
                        ui,
                        eid_key(eid_key(base, "step-shim-"), stp.id),
                        step_label,
                        p.ink,
                        p.strong,
                        13.0,
                        18.0,
                    ))
            } else {
                kui_ui::text_el(ui, step_label)
                    .flex_1()
                    .min_w_0()
                    .truncate()
                    .text_size(13.0)
                    .text_color(p.muted)
            };

            var row = kui_ui::div(ui)
                .w_full()
                .h(24.0)
                .min_w_0()
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .size(16.0)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(leading_mark)
                )
                .child(label_el);

            if bytes_eq(stp.at, "files") {
                row = row.child(
                    kui_ui::div(ui)
                        .size(14.0)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(mac_folder_icon(ui, 13.0, 11.0))
                );
            } else if !bytes_eq(stp.at, "user") {
                let tidx = find_tool_idx(tools, stp.at);
                if tidx >= 0 {
                    let tr_ic, has_tr = tool_trailing_artwork(ui, tools[tidx].app, 13.0, p);
                    if has_tr {
                        row = row.child(
                            kui_ui::div(ui)
                                .size(14.0)
                                .flex_none()
                                .flex_row()
                                .items_center()
                                .justify_center()
                                .child(tr_ic)
                        );
                    }
                }
            }
            work_box = work_box.child(row);
        } else {
            work_box = work_box.child(kui_ui::div(ui).w_full().h(24.0));
        }
        slot += 1;
    }
    work_box
}

fn build_file_rows(
    ui: kui_ui::Ui&,
    wb: const AgentWorkbench&,
    base: u64,
    files: const WorkbenchFile[:],
    max_file_rows: i64,
    extra_files: i64,
    steps: const WorkbenchStep[:],
    active_file_id: const u8[:],
    blue: kgpui::Hsla,
    blue_fg: kgpui::Hsla,
    blue_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    edge_col: kgpui::Hsla,
    ok_fg: kgpui::Hsla,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    var rows = kui_ui::div(ui).w_full().flex_col().gap(2.0);
    var idx: i64 = 0;
    while idx < max_file_rows && idx < files.len {
        let fl = files[idx];
        let feid = file_row_eid(base, fl.id);
        let is_reading = active_file_id.len > 0 && bytes_eq(active_file_id, fl.id);
        let file_used = has_used_file_strict(steps, fl.id);
        let is_open = target_matches_file(wb.inspected, fl.id);
        let row_bg = if is_reading { blue_bg } else if is_open { fill_bg } else { kgpui::transparent_black() };
        let row_hover = if is_reading { blue_bg } else { fill_bg };
        let row_hbdr = if is_reading { blue.opacity(0.35) } else { edge_col };
        let file_aria = str(fl.name, " – ", kui::tr(ui, "details", "详情"));

        var name_el = kui_ui::text_el(ui, fl.name)
            .flex_1()
            .min_w_0()
            .truncate()
            .text_size(13.0)
            .text_color(if is_reading { blue_fg } else { p.ink });
        if is_reading { name_el = name_el.font_medium(); }

        var inner = kui_ui::div(ui)
            .w_full()
            .h(28.0)
            .px_pad(5.0)
            .flex_row()
            .items_center()
            .gap(8.0)
            .min_w_0()
            .child(
                kui_ui::div(ui)
                    .size(16.0)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(file_icon(ui, fl.name, 15.0, p.muted))
            )
            .child(name_el);
        if file_used && !is_reading {
            inner = inner.child(kui::pro_check_draw(
                ui,
                eid_key(eid_key(base, "f-used-chk-"), fl.id),
                true,
                12.0,
                false,
                ok_fg,
            ));
        }
        inner = inner.child(
            kui_ui::text_el(ui, localize_default(ui, fl.meta))
                .flex_none()
                .text_size(12.0)
                .text_color(if is_reading { blue_fg } else { p.muted })
                .whitespace_nowrap()
        );

        let row_el = build_tactile_surface(
            ui,
            feid,
            file_aria,
            6.0,
            row_bg,
            row_hover,
            kgpui::transparent_black(),
            row_hbdr,
            ui.is_hovered(feid),
            is_open,
            is_open,
            false,
            inner,
            p,
            rm,
        );
        rows = rows.child(row_el);
        idx += 1;
    }

    if extra_files > 0 {
        var more_buf: u8[..48] = [];
        if is_chinese_ui(ui) {
            more_buf = buf48(str("另外 ", extra_files, " 个文件"));
        } else {
            more_buf = buf48(str("+", extra_files, " more"));
        }
        rows = rows.child(
            kui_ui::div(ui)
                .w_full()
                .h(24.0)
                .pl(28.0)
                .flex_row()
                .items_center()
                .child(kui_ui::text_el(ui, more_buf).text_size(12.0).text_color(p.muted))
        );
    }
    rows
}

fn build_overflow_logos(ui: kui_ui::Ui&, tools: const WorkbenchTool[:], start_idx: i64) -> kui_ui::El {
    var logos = kui_ui::div(ui).flex_row().items_center().gap(4.0);
    var idx = start_idx;
    var count: i64 = 0;
    while idx < tools.len && count < 3 {
        logos = logos.child(kui::pro_app_tile(ui, tools[idx].app, 26.0));
        idx += 1;
        count += 1;
    }
    logos
}

fn build_tools_row(
    ui: kui_ui::Ui&,
    wb: const AgentWorkbench&,
    base: u64,
    tools: const WorkbenchTool[:],
    shown_tool_count: i64,
    has_overflow_tools: bool,
    total_cards: i64,
    steps: const WorkbenchStep[:],
    active_at: const u8[:],
    running_text: const u8[:],
    done: bool,
    elapsed_s: f32,
    stacked: bool,
    hov_key: const u8[:],
    insp_is_agent: bool,
    card_bg: kgpui::Hsla,
    tag_bg: kgpui::Hsla,
    blue: kgpui::Hsla,
    blue_fg: kgpui::Hsla,
    blue_bg: kgpui::Hsla,
    ok_fg: kgpui::Hsla,
    ok_bg: kgpui::Hsla,
    p: kui::ProPalette,
    rm: bool,
    t_spots_out: f32[4]&,
) -> kui_ui::El {
    var row = kui_ui::div(ui).w_full();
    if stacked {
        row = row.flex_col().gap(12.0);
    } else {
        row = row.flex_row().items_stretch().justify_center().gap(16.0);
    }

    var idx: i64 = 0;
    while idx < shown_tool_count && idx < tools.len {
        let tl = tools[idx];
        let teid = tool_hit_eid(base, tl.id);
        let calling = !done && active_at.len > 0 && bytes_eq(active_at, tl.id);
        let used = has_used_tool(steps, tl.id);
        let is_open = target_matches_tool(wb.inspected, tl.id);
        let is_hov = (hov_key.len > 0 && (bytes_eq(hov_key, tl.id) || bytes_eq(hov_key, "agent"))) || insp_is_agent;
        let slot_lit = calling || is_open || is_hov;
        let t_spot = kui::pro_spring_f32(
            ui,
            eid_key(eid_key(base, "wb-t-spot-"), tl.id),
            if slot_lit { 1.0 } else { 0.0 },
            0.24,
        );
        if idx < 4 { t_spots_out[idx] = t_spot; }

        var tag_lbl: const u8[:] = kui::tr(ui, "Ready", "就绪");
        var t_bg = tag_bg;
        var t_fg = p.text;
        if calling {
            tag_lbl = kui::tr(ui, "Calling", "调用中");
            t_bg = blue_bg;
            t_fg = blue_fg;
        } else if used {
            tag_lbl = kui::tr(ui, "Used", "已使用");
            t_bg = ok_bg;
            t_fg = ok_fg;
        }

        var badge = kui_ui::div(ui)
            .h(18.0)
            .px_pad(6.0)
            .flex_none()
            .rounded(5.0)
            .bg(t_bg)
            .flex_row()
            .items_center()
            .gap(4.0);
        badge = align_self_start(badge);
        if used && !calling {
            badge = badge.child(kui::pro_check_draw(
                ui,
                eid_key(eid_key(base, "tool-used-chk-"), tl.id),
                true,
                12.0,
                false,
                t_fg,
            ));
        }
        badge = badge.child(kui::pro_swap_label(
            ui,
            eid_key(eid_key(base, "tool-st-"), tl.id),
            tag_lbl,
            11.0,
            t_fg,
            true,
        ));

        let last_txt = if tl.last.len == 0 {
            kui::tr(ui, "Nothing yet", "暂无调用记录")
        } else {
            localize_default(ui, tl.last)
        };
        let when_txt = localize_default(ui, tl.when);

        var bottom_row = kui_ui::div(ui)
            .w_full()
            .h(20.0)
            .flex_row()
            .items_center()
            .gap(8.0)
            .min_w_0();
        if calling && running_text.len > 0 {
            bottom_row = bottom_row.child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .h(18.0)
                    .overflow_hidden()
                    .flex_row()
                    .items_center()
                    .child(kui::pro_shimmer_text(
                        ui,
                        eid_key(eid_key(base, "tshim-"), tl.id),
                        localize_default(ui, running_text),
                        p.ink,
                        p.strong,
                        12.0,
                        18.0,
                    ))
            );
        } else {
            bottom_row = bottom_row.child(
                kui_ui::text_el(ui, last_txt)
                    .flex_1()
                    .min_w_0()
                    .truncate()
                    .text_size(12.0)
                    .text_color(p.text)
            );
            if when_txt.len > 0 {
                bottom_row = bottom_row.child(
                    kui_ui::text_el(ui, when_txt)
                        .flex_none()
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap()
                );
            }
        }

        let tool_aria = str(tl.name, " – ", kui::tr(ui, "details", "详情"));
        let t_border = kui::pro_mix_color(p.line, blue.opacity(0.55), t_spot);
        let t_inner = kui_ui::div(ui)
            .w_full()
            .py_pad(12.0)
            .px_pad(14.0)
            .flex_col()
            .gap(10.0)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_center()
                    .gap(10.0)
                    .min_w_0()
                    .child(kui::pro_app_tile(ui, tl.app, 30.0))
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .flex_col()
                            .child(
                                kui_ui::text_el(ui, tl.name)
                                    .text_size(13.0)
                                    .line_height(16.0)
                                    .font_medium()
                                    .text_color(p.strong)
                                    .truncate()
                            )
                            .child(
                                kui_ui::text_el(ui, localize_default(ui, tl.scope))
                                    .text_size(12.0)
                                    .line_height(16.0)
                                    .text_color(p.muted)
                                    .truncate()
                            )
                    )
                    .child(badge)
            )
            .child(bottom_row);

        let tool_hit = build_tactile_surface(
            ui,
            teid,
            tool_aria,
            12.0,
            card_bg,
            kui::pro_mix_color(card_bg, p.ink, 0.02),
            t_border,
            p.line_strong,
            ui.is_hovered(teid),
            is_open,
            is_open,
            true,
            t_inner,
            p,
            rm,
        );

        var card_wrap = kui_ui::div(ui).relative();
        if stacked {
            card_wrap = card_wrap.w_full();
        } else if total_cards >= 3 {
            card_wrap = card_wrap.flex_1().min_w_0();
        } else {
            card_wrap = card_wrap.w(258.0).min_w_0();
        }
        card_wrap = card_wrap.child(tool_hit);

        if is_open || target_matches_tool(wb.last_target, tl.id) {
            let pop_amt = kui::pro_phase(ui, eid_key(eid_key(base, "tpop-"), tl.id), is_open, 0.20, 0.15);
            if is_open || pop_amt > 0.003 {
                let anchor_h = ui.bounds_of(teid).size.height;
                let bot_y: f32 = if anchor_h > 1.0 { anchor_h + 8.0 } else { 92.0 };
                let dy: f32 = if rm { 0.0 } else { 5.0 * (1.0 - pop_amt) };
                let pop_card = build_popover_card(ui, wb, base, target_tool(tl.id), pop_amt, steps, done, elapsed_s, p, rm);
                card_wrap = card_wrap.child(
                    kui_ui::div(ui)
                        .overlay()
                        .absolute()
                        .left(0.0)
                        .right(0.0)
                        .bottom(bot_y - dy)
                        .child(pop_card)
                );
            }
        }

        row = row.child(card_wrap);
        idx += 1;
    }

    if has_overflow_tools {
        let extra_lit = extra_tools_match_active(tools, shown_tool_count, active_at)
            || (hov_key.len > 0 && bytes_eq(hov_key, "agent"))
            || insp_is_agent;
        t_spots_out[3] = kui::pro_spring_f32(
            ui,
            eid_key(base, "wb-t-spot-overflow"),
            if extra_lit { 1.0 } else { 0.0 },
            0.24,
        );
        let extra_n = tools.len - shown_tool_count;
        var summary_buf: u8[..48] = [];
        if is_chinese_ui(ui) {
            summary_buf = buf48(str("另外 ", extra_n, " 个工具"));
        } else {
            summary_buf = buf48(str("+", extra_n, " more tools"));
        }
        let logos = build_overflow_logos(ui, tools, shown_tool_count);
        var ov_card = kui_ui::div(ui)
            .id_u64(tool_overflow_eid(base))
            .relative()
            .py_pad(12.0)
            .px_pad(14.0)
            .rounded(12.0)
            .bg(card_bg)
            .border_1()
            .border_color(p.line)
            .shadow(pro_card_shadow_token(p.dark))
            .flex_col()
            .justify_between()
            .gap(10.0)
            .child(logos)
            .child(kui_ui::text_el(ui, summary_buf).text_size(12.5).font_medium().text_color(p.muted));
        if stacked {
            ov_card = ov_card.w_full();
        } else {
            ov_card = ov_card.flex_1().min_w_0();
        }
        row = row.child(ov_card);
    }

    row
}

// Dynamic geometry wire & hollow-port canvases computed directly from measured KGPUI card bounds.
fn build_wires_and_ports(
    ui: kui_ui::Ui&,
    base: u64,
    tools: const WorkbenchTool[:],
    shown_tool_count: i64,
    has_overflow_tools: bool,
    total_cards: i64,
    any_spot: f32,
    u_spot: f32,
    f_spot: f32,
    t_spots: f32[4],
    has_pulse: bool,
    pulse_prog: f32,
    has_pop: bool,
    card_bg: kgpui::Hsla,
    blue: kgpui::Hsla,
    wire_idle: kgpui::Hsla,
    wire_active: kgpui::Hsla,
) -> kui_ui::El, kui_ui::El, bool {
    let sb = ui.bounds_of(stage_eid(base));
    let ub = ui.bounds_of(user_card_eid(base));
    let ab = ui.bounds_of(agent_hit_eid(base));
    let fb = ui.bounds_of(files_card_eid(base));

    if sb.size.width <= 1.0 || sb.size.height <= 1.0 || ub.size.width <= 1.0 || ab.size.width <= 1.0 || fb.size.width <= 1.0 {
        return kui_ui::div(ui), kui_ui::div(ui), false;
    }
    // Guard against stale stacked-mode bounds on the first frame after unstacking.
    if ab.origin.x <= ub.origin.x + ub.size.width - 1.0 || fb.origin.x <= ab.origin.x + ab.size.width - 1.0 {
        return kui_ui::div(ui), kui_ui::div(ui), false;
    }

    let ox = sb.origin.x;
    let oy = sb.origin.y;
    var wires_dl = kui_ui::DrawList { .. };
    var ports_dl = kui_ui::DrawList { .. };

    let dim_idle = wire_idle.opacity(wire_idle.a * (1.0 - 0.45 * any_spot));

    // 1. User -> Agent horizontal wire
    let uy = ((ub.center().y + ab.center().y) * 0.5) - oy;
    let ux0 = ub.right() - ox;
    let ux1 = ab.left() - ox;
    let u_col = kui::pro_mix_color(dim_idle, wire_active, u_spot);
    paint_connector_pulse(
        wires_dl,
        ux0, uy, ux1, uy,
        8.0, false,
        u_col, blue,
        has_pulse && u_spot > 0.35, pulse_prog,
        1.4 + 0.65 * u_spot,
    );
    if !has_pop {
        paint_hollow_port(ports_dl, ux0, uy, u_spot > 0.35, card_bg, blue);
        paint_hollow_port(ports_dl, ux1, uy, u_spot > 0.35, card_bg, blue);
    }

    // 2. Agent -> Files horizontal wire
    let fy = ((ab.center().y + fb.center().y) * 0.5) - oy;
    let fx0 = ab.right() - ox;
    let fx1 = fb.left() - ox;
    let f_col = kui::pro_mix_color(dim_idle, wire_active, f_spot);
    paint_connector_pulse(
        wires_dl,
        fx0, fy, fx1, fy,
        8.0, false,
        f_col, blue,
        has_pulse && f_spot > 0.35, pulse_prog,
        1.4 + 0.65 * f_spot,
    );
    if !has_pop {
        paint_hollow_port(ports_dl, fx0, fy, f_spot > 0.35, card_bg, blue);
        paint_hollow_port(ports_dl, fx1, fy, f_spot > 0.35, card_bg, blue);
    }

    // 3. Agent -> Tools vertical-first rounded wires (spaced 0.18..0.82 along Agent bottom edge)
    let aw = ab.size.width;
    var slot: i64 = 0;
    while slot < total_cards && slot < 4 {
        let teid = if slot < shown_tool_count && slot < tools.len {
            tool_hit_eid(base, tools[slot].id)
        } else if has_overflow_tools {
            tool_overflow_eid(base)
        } else {
            0
        };
        if teid != 0 {
            let tb = ui.bounds_of(teid);
            if tb.size.width > 1.0 && tb.origin.y > ab.bottom() - 1.0 {
                let frac: f32 = if total_cards <= 1 {
                    0.5
                } else {
                    0.18 + 0.64 * ((slot as f32) / (total_cards - 1))
                };
                let p0x = (ab.left() + aw * frac) - ox;
                let p0y = ab.bottom() - oy;
                let p1x = tb.center().x - ox;
                let p1y = tb.top() - oy;
                let ts = t_spots[slot];
                let t_col = kui::pro_mix_color(dim_idle, wire_active, ts);
                paint_connector_pulse(
                    wires_dl,
                    p0x, p0y, p1x, p1y,
                    10.0, true,
                    t_col, blue,
                    has_pulse && ts > 0.35, pulse_prog,
                    1.4 + 0.65 * ts,
                );
                if !has_pop {
                    paint_hollow_port(ports_dl, p0x, p0y, ts > 0.35, card_bg, blue);
                    paint_hollow_port(ports_dl, p1x, p1y, ts > 0.35, card_bg, blue);
                }
            }
        }
        slot += 1;
    }

    let wires_el = kui_ui::canvas_el(ui, sb.size.width, sb.size.height, wires_dl.vertices)
        .absolute()
        .left(0.0)
        .top(0.0);
    let ports_el = kui_ui::canvas_el(ui, sb.size.width, sb.size.height, ports_dl.vertices)
        .absolute()
        .left(0.0)
        .top(0.0);
    return wires_el, ports_el, true;
}

// --- Primary Render Entry Point ---

fn render(wb: AgentWorkbench&, ui: kui_ui::Ui&) -> kui_ui::El {
    if !wb.initialized {
        init_workbench(wb, "agent-workbench");
    }
    let sid = wb.id_str();
    let base = kui_ui::eid_hash(sid);
    let p = kui::pro_palette();
    let reduced = kui::disabled_motion() || ui.reduced_motion;

    // Responsive container measurement (`< 720px` enters vertical stacked mode).
    let measured = ui.bounds_of(stage_eid(base)).size.width;
    if wb.last_vp_w > 0.0 && abs(wb.last_vp_w - ui.viewport_w) > 0.5 {
        wb.measured_width = min(1080.0, ui.viewport_w);
    } else if measured > 10.0 {
        wb.measured_width = measured;
    } else {
        wb.measured_width = min(1080.0, ui.viewport_w);
    }
    wb.last_vp_w = ui.viewport_w;
    let stacked = wb.measured_width < 720.0;

    // 1. Loading skeleton state (6 shimmer bars in 2 rows).
    if wb.loading {
        return build_loading_state(ui, base, wb.boot_at, stacked, p, reduced);
    }

    // 2. Empty state (handle "Load sample run" BEFORE rendering so state switches same-frame).
    if wb.empty || (wb.tools.len == 0 && wb.files.len == 0) {
        if ui.was_clicked(restore_demo_eid(base)) {
            wb.empty = false;
            wb.files = default_files();
            wb.tools = default_tools();
            wb.reset();
        }
        if wb.empty || (wb.tools.len == 0 && wb.files.len == 0) {
            return build_empty_state(ui, base, p, reduced);
        }
    }

    let max_file_rows = if wb.files.len > 4 { 3 } else { wb.files.len };
    let extra_files = wb.files.len - max_file_rows;
    let has_overflow_tools = wb.tools.len > 4;
    let shown_tool_count = if has_overflow_tools { 3 } else { wb.tools.len };
    let total_cards = shown_tool_count + (if has_overflow_tools { 1 } else { 0 });

    // 3. Process Escape, popover close, card/row clicks, and outside-click dismissal BEFORE building UI.
    var consumed = false;
    if ui.was_clicked(pop_close_eid(base)) {
        wb.inspect(WorkbenchTarget.None);
        consumed = true;
    }
    if !consumed && !target_is_none(wb.inspected) && ui.key_pressed_named("Escape") {
        wb.inspect(WorkbenchTarget.None);
        ui.set_focus(base, true);
        consumed = true;
    }
    if !consumed && (ui.was_clicked(agent_hit_eid(base)) || ui.was_clicked(work_log_eid(base))) {
        wb.inspect(target_agent());
        consumed = true;
    }
    if !consumed {
        consumed = check_file_row_clicks(wb, ui, base, wb.files, max_file_rows);
    }
    if !consumed {
        consumed = check_tool_card_clicks(wb, ui, base, wb.tools, shown_tool_count);
    }
    if !consumed && !target_is_none(wb.inspected) {
        let _ = check_outside_dismiss(wb, ui, base, wb.files, max_file_rows, wb.tools, shown_tool_count);
    }

    // 4. Auto-advance demo steps smoothly every 2.65s when live and no popover is open.
    let now = kui_ui::now_secs();
    let phase_elapsed = (now - wb.phase_started) as f32;
    let step_period: f32 = 2.65;
    if wb.live && !reduced && !wb.use_custom_steps && target_is_none(wb.inspected) {
        if phase_elapsed >= step_period {
            wb.advance_demo_step();
        }
        ui.request_animation_frame();
    } else if !wb.is_done() && !reduced {
        ui.request_animation_frame();
    }

    let elapsed_s = (now - wb.boot_at) as f32;
    let raw_pulse = (elapsed_s / 1.35) - floor((elapsed_s / 1.35) as f64) as f32;
    let pulse_prog = kui_ui::clamp01(raw_pulse);
    let has_pulse = !reduced;

    // 5. Derive active steps, active link, and active file purely from step data (ZERO hardcoded indices).
    let done = wb.is_done();
    let steps = wb.active_steps();
    let vis_steps = wb.visible_steps();
    let run_idx = find_running_step_idx(steps, done);
    var active_at_buf: u8[..48] = [];
    var running_text_buf: u8[..128] = [];
    if run_idx >= 0 {
        active_at_buf = steps[run_idx].at;
        running_text_buf = steps[run_idx].text;
    }

    var active_file_buf: u8[..48] = [];
    if wb.has_reading_override {
        active_file_buf = wb.reading_override;
    } else if run_idx >= 0 && bytes_eq(steps[run_idx].at, "files") {
        if steps[run_idx].has_file_id {
            active_file_buf = steps[run_idx].file_id;
        } else if wb.files.len > 0 {
            active_file_buf = wb.files[0].id;
        }
    }

    // 6. Palette & spotlight springs.
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { kui_ui::rgb(0xffffff) };
    let fill_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.04) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.03) };
    let edge_col = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.08) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.08) };
    let tag_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.07) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.05) };
    let blue = if p.dark { kui_ui::rgba(0x4d8dffda) } else { kui_ui::rgba(0x0060e2c7) };
    let blue_fg = if p.dark { kui_ui::rgb(0x8ab4ff) } else { kui_ui::rgb(0x0060e2) };
    let blue_bg = if p.dark { kgpui::hsla(218.0 / 360.0, 1.0, 0.65, 0.12) } else { kgpui::hsla(215.0 / 360.0, 1.0, 0.44, 0.065) };
    let wire_idle = if p.dark { kui_ui::rgba(0x4d8dff47) } else { kui_ui::rgba(0x0060e238) };
    let wire_active = kui::pro_mix_color(wire_idle, blue, 0.62);
    let ok_fg = p.green_ink;
    let ok_bg = p.green_soft;

    wb.hovered_link = detect_hovered_link(ui, base, wb.files, max_file_rows, wb.tools, shown_tool_count);
    let insp_is_agent = target_is_agent(wb.inspected);
    let insp_is_files = target_is_files(wb.inspected);
    let has_pop = !target_is_none(wb.inspected);
    let any_focus = wb.hovered_link.len > 0 || has_pop;
    let any_spot = kui::pro_spring_f32(ui, eid_key(base, "wb-any-spot"), if any_focus { 1.0 } else { 0.0 }, 0.22);

    let u_lit = (active_at_buf.len > 0 && bytes_eq(active_at_buf, "user"))
        || (wb.hovered_link.len > 0 && (bytes_eq(wb.hovered_link, "user") || bytes_eq(wb.hovered_link, "agent")))
        || insp_is_agent;
    let u_spot = kui::pro_spring_f32(ui, eid_key(base, "wb-u-spot"), if u_lit { 1.0 } else { 0.0 }, 0.24);

    let f_lit = (active_at_buf.len > 0 && bytes_eq(active_at_buf, "files"))
        || (wb.hovered_link.len > 0 && (bytes_eq(wb.hovered_link, "files") || bytes_eq(wb.hovered_link, "agent")))
        || insp_is_files
        || insp_is_agent;
    let f_spot = kui::pro_spring_f32(ui, eid_key(base, "wb-f-spot"), if f_lit { 1.0 } else { 0.0 }, 0.24);

    // 7. Column 1: User Card (Left)
    let user_msg = localize_default(ui, wb.user.message);
    var user_card = kui_ui::div(ui)
        .id_u64(user_card_eid(base))
        .relative()
        .p(14.0)
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(kui::pro_mix_color(p.line, blue.opacity(0.55), u_spot))
        .shadow(pro_card_shadow_token(p.dark))
        .flex_col()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(8.0)
                .min_w_0()
                .child(kui::pro_person_avatar(ui, wb.user.name, 26.0, false, wb.user.presence))
                .child(
                    kui_ui::text_el(ui, wb.user.name)
                        .min_w_0()
                        .truncate()
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.strong)
                )
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(10.0)
                .py_pad(8.0)
                .rounded(10.0)
                .rounded_tl(4.0)
                .bg(fill_bg)
                .border_1()
                .border_color(edge_col)
                .max_h(98.0)
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, user_msg)
                        .text_size(13.0)
                        .line_height(20.0)
                        .text_color(p.ink)
                )
        );
    if stacked {
        user_card = user_card.w_full();
    } else {
        user_card = user_card.flex_grow(1.0).min_w_0();
    }

    // 8. Column 2: Central Agent Card
    let is_working = run_idx >= 0 && !done;
    let agent_open = insp_is_agent;
    let agent_name_loc = localize_default(ui, wb.agent.name);
    let agent_sub_loc = localize_default(ui, wb.agent.subtitle);
    let agent_aria = str(agent_name_loc, " – ", kui::tr(ui, "details", "详情"));

    let work_box = build_work_log(
        ui,
        base,
        steps.len,
        vis_steps,
        wb.tools,
        done,
        elapsed_s,
        fill_bg,
        edge_col,
        blue,
        ok_fg,
        p,
        reduced,
    );

    let agent_status_pill = if done {
        kui_ui::div(ui)
            .h(22.0)
            .px_pad(8.0)
            .flex_none()
            .rounded(6.0)
            .bg(ok_bg)
            .flex_row()
            .items_center()
            .gap(5.0)
            .child(kui::pro_check_draw(ui, eid_key(base, "wb-done-chk"), true, 12.0, false, ok_fg))
            .child(kui::pro_swap_label(ui, eid_key(base, "wb-agent-st"), kui::tr(ui, "Done", "已完成"), 12.0, ok_fg, true))
    } else if is_working {
        kui_ui::div(ui)
            .h(22.0)
            .px_pad(8.0)
            .flex_none()
            .rounded(6.0)
            .bg(blue_bg)
            .flex_row()
            .items_center()
            .gap(6.0)
            .child(spinning_arc(ui, 12.0, 1.7, blue_fg, elapsed_s, !reduced))
            .child(kui::pro_swap_label(ui, eid_key(base, "wb-agent-st"), kui::tr(ui, "Working", "运行中"), 12.0, blue_fg, true))
    } else {
        kui_ui::div(ui)
            .h(22.0)
            .px_pad(8.0)
            .flex_none()
            .rounded(6.0)
            .bg(tag_bg)
            .flex_row()
            .items_center()
            .child(kui::pro_swap_label(ui, eid_key(base, "wb-agent-st"), kui::tr(ui, "Ready", "就绪"), 12.0, p.text, true))
    };

    var agent_text_col = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_col()
        .child(
            kui_ui::text_el(ui, agent_name_loc)
                .text_size(13.0)
                .line_height(16.0)
                .font_medium()
                .text_color(p.strong)
                .truncate()
        );
    if wb.agent.subtitle.len > 0 {
        agent_text_col = agent_text_col.child(
            kui_ui::text_el(ui, agent_sub_loc)
                .text_size(12.0)
                .line_height(16.0)
                .text_color(p.muted)
                .truncate()
        );
    }

    let main_seed = agent_avatar_seed(wb.agent);
    let agent_inner = kui_ui::div(ui)
        .w_full()
        .p(14.0)
        .flex_col()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(8.0)
                .min_w_0()
                .child(kui::agent_avatar(ui, main_seed, 28.0, blue, is_working))
                .child(agent_text_col)
                .child(agent_status_pill)
        )
        .child(work_box);

    let agent_base_border = if agent_open { blue.opacity(0.55) } else { p.line };
    let agent_hov = ui.is_hovered(agent_hit_eid(base)) || ui.is_hovered(work_log_eid(base));
    let agent_hit = build_tactile_surface(
        ui,
        agent_hit_eid(base),
        agent_aria,
        12.0,
        card_bg,
        kui::pro_mix_color(card_bg, p.ink, 0.02),
        agent_base_border,
        p.line_strong,
        agent_hov,
        agent_open,
        agent_open,
        true,
        agent_inner,
        p,
        reduced,
    );

    var agent_wrap = kui_ui::div(ui).relative();
    if stacked {
        agent_wrap = agent_wrap.w_full();
    } else {
        agent_wrap = agent_wrap.flex_grow(1.38).min_w_0();
    }
    agent_wrap = agent_wrap.child(agent_hit);

    if agent_open || target_is_agent(wb.last_target) {
        let pop_amt = kui::pro_phase(ui, eid_key(base, "agent-pop-layer"), agent_open, 0.20, 0.15);
        if agent_open || pop_amt > 0.003 {
            let anchor_h = ui.bounds_of(agent_hit_eid(base)).size.height;
            let top_y: f32 = if anchor_h > 1.0 { anchor_h + 8.0 } else { 156.0 };
            let dy: f32 = if reduced { 0.0 } else { 5.0 * (1.0 - pop_amt) };
            let pop_card = build_popover_card(ui, wb, base, target_agent(), pop_amt, steps, done, elapsed_s, p, reduced);
            agent_wrap = agent_wrap.child(
                kui_ui::div(ui)
                    .overlay()
                    .absolute()
                    .left(0.0)
                    .right(0.0)
                    .top(top_y + dy)
                    .child(pop_card)
            );
        }
    }

    // 9. Column 3: Files Card (Right)
    let file_rows = build_file_rows(
        ui,
        wb,
        base,
        wb.files,
        max_file_rows,
        extra_files,
        steps,
        active_file_buf,
        blue,
        blue_fg,
        blue_bg,
        fill_bg,
        edge_col,
        ok_fg,
        p,
        reduced,
    );

    var files_count_buf: u8[..48] = [];
    if is_chinese_ui(ui) {
        files_count_buf = buf48(str(wb.files.len, " 个文件"));
    } else if wb.files.len == 1 {
        files_count_buf = buf48("1 file");
    } else {
        files_count_buf = buf48(str(wb.files.len, " files"));
    }

    var files_card = kui_ui::div(ui)
        .id_u64(files_card_eid(base))
        .relative()
        .pt(14.0)
        .px_pad(10.0)
        .pb(10.0)
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(kui::pro_mix_color(p.line, blue.opacity(0.50), f_spot))
        .shadow(pro_card_shadow_token(p.dark))
        .flex_col()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(4.0)
                .flex_row()
                .items_center()
                .gap(10.0)
                .min_w_0()
                .child(
                    kui_ui::div(ui)
                        .size(30.0)
                        .flex_none()
                        .rounded(8.0)
                        .bg(p.logo_tile)
                        .border_1()
                        .border_color(p.line)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(mac_folder_icon(ui, 18.0, 15.0))
                )
                .child(
                    kui_ui::div(ui)
                        .min_w_0()
                        .flex_col()
                        .child(
                            kui_ui::text_el(ui, kui::tr(ui, "Uploaded files", "已上传文件"))
                                .text_size(13.0)
                                .line_height(16.0)
                                .font_medium()
                                .text_color(p.strong)
                                .truncate()
                        )
                        .child(
                            kui_ui::text_el(ui, files_count_buf)
                                .text_size(12.0)
                                .line_height(16.0)
                                .text_color(p.muted)
                        )
                )
        )
        .child(file_rows);
    if stacked {
        files_card = files_card.w_full();
    } else {
        files_card = files_card.flex_grow(1.08).min_w_0();
    }

    // Render active or exiting File popover anchored below Files Card.
    var active_file_pop_id: u8[..48] = [];
    var file_pop_open = false;
    match wb.inspected {
        File f => {
            active_file_pop_id = f.id;
            file_pop_open = true;
        },
        _ => {
            match wb.last_target {
                File lf => { active_file_pop_id = lf.id; },
                _ => {},
            }
        },
    }
    if active_file_pop_id.len > 0 {
        let fpop_amt = kui::pro_phase(ui, eid_key(eid_key(base, "fpop-"), active_file_pop_id), file_pop_open, 0.20, 0.15);
        if file_pop_open || fpop_amt > 0.003 {
            let anchor_h = ui.bounds_of(files_card_eid(base)).size.height;
            let top_y: f32 = if anchor_h > 1.0 { anchor_h + 8.0 } else { 164.0 };
            let dy: f32 = if reduced { 0.0 } else { 5.0 * (1.0 - fpop_amt) };
            let pop_card = build_popover_card(ui, wb, base, target_file(active_file_pop_id), fpop_amt, steps, done, elapsed_s, p, reduced);
            files_card = files_card.child(
                kui_ui::div(ui)
                    .overlay()
                    .absolute()
                    .left(0.0)
                    .right(0.0)
                    .top(top_y + dy)
                    .child(pop_card)
            );
        }
    }

    // 10. Bottom Tools Row (1..4+ tools with automatic overflow card).
    var t_spots: f32[4] = [0.0; 4];
    let tools_row = build_tools_row(
        ui,
        wb,
        base,
        wb.tools,
        shown_tool_count,
        has_overflow_tools,
        total_cards,
        steps,
        active_at_buf,
        running_text_buf,
        done,
        elapsed_s,
        stacked,
        wb.hovered_link,
        insp_is_agent,
        card_bg,
        tag_bg,
        blue,
        blue_fg,
        blue_bg,
        ok_fg,
        ok_bg,
        p,
        reduced,
        t_spots,
    );

    // 11. Assemble Top Row & Stage with Dynamic Background Wires + Foreground Hollow Ports.
    var top_row = kui_ui::div(ui).w_full();
    if stacked {
        top_row = top_row.flex_col().gap(12.0);
    } else {
        top_row = top_row.flex_row().items_center().gap(28.0);
    }
    top_row = top_row
        .child(user_card)
        .child(agent_wrap)
        .child(files_card);

    var stage = kui_ui::div(ui)
        .id_u64(stage_eid(base))
        .w_full()
        .max_w(1080.0)
        .relative()
        .flex_col()
        .gap(if stacked { 12.0 } else { 54.0 });

    if !stacked {
        let wires_bg, ports_fg, has_geom = build_wires_and_ports(
            ui,
            base,
            wb.tools,
            shown_tool_count,
            has_overflow_tools,
            total_cards,
            any_spot,
            u_spot,
            f_spot,
            t_spots,
            has_pulse,
            pulse_prog,
            has_pop,
            card_bg,
            blue,
            wire_idle,
            wire_active,
        );
        if has_geom {
            stage = stage.child(wires_bg).child(top_row).child(tools_row);
            if !has_pop {
                stage = stage.child(ports_fg);
            }
        } else {
            // Request a single settle frame so measured card bounds paint wires cleanly.
            ui.request_animation_frame();
            stage = stage.child(top_row).child(tools_row);
        }
    } else {
        stage = stage.child(top_row).child(tools_row);
    }

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(wb.title)
        .tab_index(0)
        .w_full()
        .py_pad(16.0)
        .relative()
        .flex_row()
        .justify_center()
        .child(stage)
}

// Backwards-compatible argument order overload (`render(ui, wb)`).
fn render(ui: kui_ui::Ui&, wb: AgentWorkbench&) -> kui_ui::El {
    wb.render(ui)
}

// --- Session-Isolated Preview Demo (previews[16]) ---

var previews: AgentWorkbench[16] = [AgentWorkbench {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("agent-workbench"); }
    buf48(str("agent-workbench-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let wb .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        init_workbench(wb, sid);
    }
    wb.render(ui)
}
