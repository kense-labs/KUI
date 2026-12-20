// MemoryGraph — Radial agent memory and tool-reach graph with provenance cards, live pulses,
// Gradient Floor washes, connected-path hover spotlight, and anchored floating popovers.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, and interaction pure-K port of upstream KUI:
//   - registry/src/components/memory_graph.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs ("memory-graph")

namespace kui_memory_graph;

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

// --- Constants & Upstream Vector SVG Artwork (Rust memory_graph.rs L29-35) ---

const STAGE_H: f32 = 564.0;
const CARD_H: f32 = 74.0;
const AGENT_H: f32 = 100.0;
const STACK_BREAKPOINT: f32 = 640.0;
const POPOVER_W: f32 = 272.0;
const CYCLE_INTERVAL_S: f64 = 3.4;
const PULSE_PERIOD_S: f32 = 1.45;
const WASH_DURATION_S: f32 = 1.0;
const NEG_FRAC_PI_2: f32 = -1.5707963;

const CHAT_BUBBLE_SVG: const u8[:] = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\" width=\"32\" height=\"32\"><path d=\"M9 3.5h9A3 3 0 0 1 21 6.5v6a3 3 0 0 1-3 3h-.5V18l-3-2.5H9a3 3 0 0 1-3-3v-6a3 3 0 0 1 3-3Z\" fill=\"#00A1FF\"/><path d=\"M3 9.5a3 3 0 0 1 3-3h8a3 3 0 0 1 3 3v5.5a3 3 0 0 1-3 3H9.2L5.5 21v-3H6a3 3 0 0 1-3-3z\" fill=\"#3CC7FF\"/></svg>";

const EXCEL_SVG: const u8[:] = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 32 32\" width=\"32\" height=\"32\"><path d=\"M19.581 15.35 8.512 13.4v14.409A1.192 1.192 0 0 0 9.705 29h19.1A1.192 1.192 0 0 0 30 27.809V22.5Z\" fill=\"#185C37\"/><path d=\"M19.581 3H9.705A1.192 1.192 0 0 0 8.512 4.191V9.5L19.581 16l5.861 1.95L30 16V9.5Z\" fill=\"#21A366\"/><path d=\"M8.512 9.5h11.069V16H8.512Z\" fill=\"#107C41\"/><path d=\"M28.806 3h-9.225v6.5H30V4.191A1.192 1.192 0 0 0 28.806 3Z\" fill=\"#33C481\"/><path d=\"M19.581 16H30v6.5H19.581Z\" fill=\"#107C41\"/><rect x=\"2\" y=\"8\" width=\"16\" height=\"16\" rx=\"1.19\" fill=\"#107C41\"/><path d=\"m5.9 20.4 3.27-5.07-3-5.04h2.4l1.64 3.2c.15.3.25.53.3.68h.02c.1-.24.22-.46.34-.7l1.75-3.18h2.21l-3.07 5.01 3.15 5.1h-2.36l-1.89-3.54a2.86 2.86 0 0 1-.22-.47h-.03a2.2 2.2 0 0 1-.22.46l-1.95 3.55Z\" fill=\"#ffffff\"/></svg>";

const WORD_SVG: const u8[:] = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 32 32\" width=\"32\" height=\"32\"><path d=\"M28.806 3H9.705A1.192 1.192 0 0 0 8.512 4.191V9.5L19.581 12.75 30 9.5V4.191A1.192 1.192 0 0 0 28.806 3Z\" fill=\"#41A5EE\"/><path d=\"M30 9.5H8.512V16l11.069 1.95L30 16Z\" fill=\"#2B7CD3\"/><path d=\"M8.512 16v6.5l10.418 1.3L30 22.5V16Z\" fill=\"#185ABD\"/><path d=\"M9.705 29h19.1A1.192 1.192 0 0 0 30 27.809V22.5H8.512v5.309A1.192 1.192 0 0 0 9.705 29Z\" fill=\"#103F91\"/><rect x=\"2\" y=\"8\" width=\"16\" height=\"16\" rx=\"1.19\" fill=\"#185ABD\"/><path d=\"M7.05 19.1c.04.27.06.5.07.7h.03c.02-.19.05-.42.1-.69l.11-.6 1.24-5.33h1.6l1.29 5.25c.07.31.13.62.16.94h.03c.03-.31.07-.61.12-.91l1.03-5.28h1.46l-1.8 7.64h-1.71l-1.23-5.07a7.6 7.6 0 0 1-.12-.62 5.6 5.6 0 0 1-.06-.4h-.02l-.08.44c-.03.17-.07.36-.11.56l-1.15 5.09H6.39l-1.84-7.64h1.5l1.13 5.35c.03.11.05.25.07.42Z\" fill=\"#ffffff\"/></svg>";

const PDF_SVG: const u8[:] = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\" width=\"32\" height=\"32\"><rect x=\"2\" y=\"2\" width=\"20\" height=\"20\" rx=\"5\" fill=\"#B30B00\"/><path d=\"M17.6 14.05c-.62-.63-2.3-.37-2.7-.32-.6-.57-1-1.27-1.15-1.52.21-.62.36-1.24.37-1.9 0-.57-.23-1.19-.87-1.19-.23 0-.45.14-.57.33-.28.48-.17 1.45.27 2.45a15.7 15.7 0 0 1-1.03 2.58c-.95.37-2.95 1.29-3.14 2.3-.06.3.04.6.27.79.23.18.5.25.78.25 1.13 0 2.26-1.55 3.03-2.89.65-.21 1.67-.52 2.69-.7 1.2 1.06 2.25 1.23 2.79 1.23.73 0 1-.32 1.08-.53.15-.37.03-.78-.1-.88Zm-.75.52c-.04.22-.26.37-.6.37-.08 0-.17-.01-.26-.04-.61-.15-1.18-.45-1.67-.85.41-.06 1.34-.15 2.01 0 .26.07.53.23.52.52Zm-4.22-5.13c.04-.07.12-.11.2-.11.21 0 .25.25.25.46-.02.48-.11.95-.27 1.41-.35-.92-.28-1.56-.18-1.76Zm-.04 4.39c.25-.48.6-1.37.73-1.74.28.47.75 1.02 1 1.27 0 .02-.98.21-1.73.47Zm-1.84 1.24c-.72 1.18-1.46 1.93-1.86 1.93a.38.38 0 0 1-.21-.06.32.32 0 0 1-.12-.28c.05-.43.88-1.05 2.19-1.59Z\" fill=\"#ffffff\"/></svg>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:memory_graph:slot0",  "demo:memory_graph:slot1",
    "demo:memory_graph:slot2",  "demo:memory_graph:slot3",
    "demo:memory_graph:slot4",  "demo:memory_graph:slot5",
    "demo:memory_graph:slot6",  "demo:memory_graph:slot7",
    "demo:memory_graph:slot8",  "demo:memory_graph:slot9",
    "demo:memory_graph:slot10", "demo:memory_graph:slot11",
    "demo:memory_graph:slot12", "demo:memory_graph:slot13",
    "demo:memory_graph:slot14", "demo:memory_graph:slot15",
];

// --- Scoped ElementId Helpers (100% instance-scoped by `base`, zero global collisions!) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "memory-graph" })
}

fn stage_eid(base: u64) -> u64 { eid_key(base, "mg-stage") }
fn wires_canvas_eid(base: u64) -> u64 { eid_key(base, "mg-wires") }
fn agent_btn_eid(base: u64) -> u64 { eid_key(base, "mg-agent") }
fn agent_st_shim_eid(base: u64) -> u64 { eid_key(base, "agent-st-shim") }
fn mem_cnt_eid(base: u64) -> u64 { eid_key(base, "mg-mem-cnt") }
fn tool_cnt_eid(base: u64) -> u64 { eid_key(base, "mg-tool-cnt") }
fn pop_card_eid(base: u64) -> u64 { eid_key(base, "mg-pop") }
fn ov_pres_eid(base: u64) -> u64 { eid_key(base, "mg-ov-pres") }
fn ov_vtx_eid(base: u64) -> u64 { eid_key(base, "mg-ov-vtx") }
fn add_drop_file_eid(base: u64) -> u64 { eid_key(base, "add-drop-file") }
fn close_add_eid(base: u64) -> u64 { eid_key(base, "close-add") }
fn close_mem_eid(base: u64) -> u64 { eid_key(base, "close-mem") }
fn close_tool_eid(base: u64) -> u64 { eid_key(base, "close-tool") }
fn mem_more_eid(base: u64) -> u64 { eid_key(base, "mem-more") }
fn tool_more_eid(base: u64) -> u64 { eid_key(base, "tool-more") }
fn restore_mg_eid(base: u64) -> u64 { eid_key(base, "restore-mg") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "mg-toast") }

fn mem_card_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(eid_key(base, "mem"), mid)
}

fn tool_card_eid(base: u64, tid: const u8[:]) -> u64 {
    eid_key(eid_key(base, "mtool"), tid)
}

fn cat_row_eid(base: u64, cid: const u8[:]) -> u64 {
    eid_key(eid_key(base, "cat"), cid)
}

fn mem_sw_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(eid_key(base, "msw"), mid)
}

fn tool_sw_eid(base: u64, tid: const u8[:]) -> u64 {
    eid_key(eid_key(base, "tsw"), tid)
}

fn mem_forget_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(eid_key(base, "mforget"), mid)
}

fn mem_op_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(eid_key(base, "mem-op"), mid)
}

fn tool_op_eid(base: u64, tid: const u8[:]) -> u64 {
    eid_key(eid_key(base, "mtool-op"), tid)
}

fn tool_when_eid(base: u64, tid: const u8[:]) -> u64 {
    eid_key(eid_key(base, "twhen"), tid)
}

fn mem_wash_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(eid_key(base, "mem-wash"), mid)
}

fn tool_wash_eid(base: u64, tid: const u8[:]) -> u64 {
    eid_key(eid_key(base, "mtool-wash"), tid)
}

// --- UTF-8 Safe Bounded Buffers, Strings, Shadows & Math Helpers ---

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

fn ends_with_ci(s: const u8[:], suf: const u8[:]) -> bool {
    var end = s.len;
    while end > 0 && (s[end - 1] == ' ' || s[end - 1] == '\t' || s[end - 1] == '\n' || s[end - 1] == '\r') {
        end -= 1;
    }
    if end < suf.len { return false; }
    let off = end - suf.len;
    var idx: i64 = 0;
    while idx < suf.len {
        var c = s[off + idx];
        if c >= 'A' && c <= 'Z' { c = c + 32; }
        var sc = suf[idx];
        if sc >= 'A' && sc <= 'Z' { sc = sc + 32; }
        if c != sc { return false; }
        idx += 1;
    }
    true
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn tr_zh(zh: bool, en: const u8[:], cn: const u8[:]) -> const u8[:] {
    if zh { cn } else { en }
}

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

fn signum_f32(v: f32) -> f32 {
    if v < 0.0 { -1.0 } else { 1.0 }
}

fn mg_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.045), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn mg_shadow_xs() -> kgpui::BoxShadow {
    kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 1.0), 2.0, 0.0)
}

// --- Public Data Types & Fluent Builders (1:1 Rust Parity) ---

enum MemoryArtifactKind {
    File,
    Chat,
    Email,
    Link,
}

struct MemoryArtifact {
    name: u8[..64] = [],
    kind: MemoryArtifactKind = MemoryArtifactKind.File,
    has_app: bool = false,
    app: u8[..32] = [],
}

fn artifact_file(name: const u8[:]) -> MemoryArtifact {
    MemoryArtifact {
        name: buf64(name),
        kind: MemoryArtifactKind.File,
        has_app: false,
        app: [],
    }
}

fn artifact_chat(name: const u8[:]) -> MemoryArtifact {
    MemoryArtifact {
        name: buf64(name),
        kind: MemoryArtifactKind.Chat,
        has_app: false,
        app: [],
    }
}

fn artifact_email(name: const u8[:]) -> MemoryArtifact {
    MemoryArtifact {
        name: buf64(name),
        kind: MemoryArtifactKind.Email,
        has_app: true,
        app: buf32("gmail"),
    }
}

fn artifact_link(name: const u8[:]) -> MemoryArtifact {
    MemoryArtifact {
        name: buf64(name),
        kind: MemoryArtifactKind.Link,
        has_app: false,
        app: [],
    }
}

// Short Rust-mirroring aliases for `MemoryArtifact::file/chat/email/link`.
fn file(name: const u8[:]) -> MemoryArtifact { artifact_file(name) }
fn chat(name: const u8[:]) -> MemoryArtifact { artifact_chat(name) }
fn email(name: const u8[:]) -> MemoryArtifact { artifact_email(name) }
fn link(name: const u8[:]) -> MemoryArtifact { artifact_link(name) }

fn with_app(art: MemoryArtifact, app: const u8[:]) -> MemoryArtifact {
    var out = art;
    out.has_app = app.len > 0;
    out.app = buf32(app);
    out
}

struct IdBuf {
    val: u8[..32] = [],
}

fn id_buf(s: const u8[:]) -> IdBuf {
    IdBuf { val: buf32(s) }
}

fn id_in_list(list: const IdBuf[:], target: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < list.len {
        if bytes_eq(list[idx].val, target) { return true; }
        idx += 1;
    }
    false
}

fn push_unique_id(list: IdBuf[..16]&, target: const u8[:]) {
    if target.len == 0 { return; }
    if id_in_list(list, target) { return; }
    if list.len < 16 {
        list.push(id_buf(target));
    }
}

struct MemoryNode {
    id: u8[..32] = [],
    text: u8[..96] = [],
    source: u8[..80] = [],
    tag: u8[..32] = [],
    artifact: MemoryArtifact = MemoryArtifact {},
    has_via: bool = false,
    via: u8[..32] = [],
    has_replaces: bool = false,
    replaces: u8[..32] = [],
    outdated: bool = false,
    related: IdBuf[..8] = [],
    learned: u8[..24] = [],
    uses: i64 = 4,
    disabled: bool = false,
}

fn memory_node(
    id: const u8[:],
    text: const u8[:],
    source: const u8[:],
    artifact: MemoryArtifact,
) -> MemoryNode {
    MemoryNode {
        id: buf32(id),
        text: buf96(text),
        source: buf80(source),
        tag: buf32("Context"),
        artifact: artifact,
        has_via: false,
        via: [],
        has_replaces: false,
        replaces: [],
        outdated: false,
        related: [],
        learned: buf24("Nov 14"),
        uses: 4,
        disabled: false,
    }
}

fn new(
    id: const u8[:],
    text: const u8[:],
    source: const u8[:],
    artifact: MemoryArtifact,
) -> MemoryNode {
    memory_node(id, text, source, artifact)
}

fn with_tag(node: MemoryNode, tag: const u8[:]) -> MemoryNode {
    var out = node;
    out.tag = buf32(tag);
    out
}

fn with_via(node: MemoryNode, tool_id: const u8[:]) -> MemoryNode {
    var out = node;
    out.has_via = tool_id.len > 0;
    out.via = buf32(tool_id);
    out
}

fn with_replaces(node: MemoryNode, old_id: const u8[:]) -> MemoryNode {
    var out = node;
    out.has_replaces = old_id.len > 0;
    out.replaces = buf32(old_id);
    out
}

fn with_outdated(node: MemoryNode, outdated: bool) -> MemoryNode {
    var out = node;
    out.outdated = outdated;
    out
}

fn with_related(node: MemoryNode, ids: const (const u8[:])[:]) -> MemoryNode {
    var out = node;
    out.related = [];
    var idx: i64 = 0;
    while idx < ids.len && out.related.len < 8 {
        if ids[idx].len > 0 {
            out.related.push(id_buf(ids[idx]));
        }
        idx += 1;
    }
    out
}

fn with_related_1(node: MemoryNode, id0: const u8[:]) -> MemoryNode {
    var out = node;
    out.related = [];
    if id0.len > 0 { out.related.push(id_buf(id0)); }
    out
}

fn with_related_2(node: MemoryNode, id0: const u8[:], id1: const u8[:]) -> MemoryNode {
    var out = node;
    out.related = [];
    if id0.len > 0 { out.related.push(id_buf(id0)); }
    if id1.len > 0 { out.related.push(id_buf(id1)); }
    out
}

fn with_stats(node: MemoryNode, learned: const u8[:], uses: i64) -> MemoryNode {
    var out = node;
    out.learned = buf24(learned);
    out.uses = uses;
    out
}

fn with_disabled(node: MemoryNode, disabled: bool) -> MemoryNode {
    var out = node;
    out.disabled = disabled;
    out
}

struct MemoryTool {
    id: u8[..32] = [],
    name: u8[..48] = [],
    app: u8[..48] = [],
    access: u8[..32] = [],
    scope: u8[..48] = [],
    note: u8[..80] = [],
    when: u8[..32] = [],
    calls: i64 = 8,
    disabled: bool = false,
}

fn memory_tool(
    id: const u8[:],
    name: const u8[:],
    access: const u8[:],
    scope: const u8[:],
) -> MemoryTool {
    MemoryTool {
        id: buf32(id),
        name: buf48(name),
        app: buf48(name),
        access: buf32(access),
        scope: buf48(scope),
        note: buf80("Ready to run"),
        when: buf32("1h ago"),
        calls: 8,
        disabled: false,
    }
}

fn new(
    id: const u8[:],
    name: const u8[:],
    access: const u8[:],
    scope: const u8[:],
) -> MemoryTool {
    memory_tool(id, name, access, scope)
}

fn with_app(tool: MemoryTool, app: const u8[:]) -> MemoryTool {
    var out = tool;
    out.app = buf48(app);
    out
}

fn with_last(tool: MemoryTool, note: const u8[:], when: const u8[:]) -> MemoryTool {
    var out = tool;
    out.note = buf80(note);
    out.when = buf32(when);
    out
}

fn with_calls(tool: MemoryTool, calls: i64) -> MemoryTool {
    var out = tool;
    out.calls = calls;
    out
}

fn with_disabled(tool: MemoryTool, disabled: bool) -> MemoryTool {
    var out = tool;
    out.disabled = disabled;
    out
}

struct MemoryAgent {
    id: u8[..32] = [],
    name: u8[..48] = [],
    subtitle: u8[..64] = [],
}

fn memory_agent(
    id: const u8[:],
    name: const u8[:],
    subtitle: const u8[:],
) -> MemoryAgent {
    MemoryAgent {
        id: buf32(id),
        name: buf48(name),
        subtitle: buf64(subtitle),
    }
}

fn new(
    id: const u8[:],
    name: const u8[:],
    subtitle: const u8[:],
) -> MemoryAgent {
    memory_agent(id, name, subtitle)
}

enum MemoryNodeKind {
    Memory,
    Tool,
}

enum MemoryGraphOverlay {
    None,
    AddMenu,
    Memory { id: u8[..32] },
    Tool { id: u8[..32] },
}

fn overlay_none() -> MemoryGraphOverlay { MemoryGraphOverlay.None }
fn overlay_add_menu() -> MemoryGraphOverlay { MemoryGraphOverlay.AddMenu }
fn overlay_memory(id: const u8[:]) -> MemoryGraphOverlay { MemoryGraphOverlay.Memory { id: buf32(id) } }
fn overlay_tool(id: const u8[:]) -> MemoryGraphOverlay { MemoryGraphOverlay.Tool { id: buf32(id) } }

fn overlay_is_some(ov: MemoryGraphOverlay) -> bool {
    match ov {
        None => false,
        _ => true,
    }
}

fn overlay_eq(lhs: MemoryGraphOverlay, rhs: MemoryGraphOverlay) -> bool {
    match lhs {
        None => match rhs { None => true, _ => false },
        AddMenu => match rhs { AddMenu => true, _ => false },
        Memory lm => match rhs { Memory rm => bytes_eq(lm.id, rm.id), _ => false },
        Tool lt => match rhs { Tool rt => bytes_eq(lt.id, rt.id), _ => false },
    }
}

fn overlay_key_hash(ov: MemoryGraphOverlay) -> i64 {
    match ov {
        None => 0,
        AddMenu => 1,
        Memory om => (kui_ui::eid_child(2, om.id) & 0x7fffffff) as i64,
        Tool ot => (kui_ui::eid_child(3, ot.id) & 0x7fffffff) as i64,
    }
}

enum MemoryGraphEvent {
    OverlayChanged { overlay: MemoryGraphOverlay },
    Toggled { kind: MemoryNodeKind, id: u8[..32], enabled: bool },
    MemoryForgotten { id: u8[..32] },
    FileAdded { memory_id: u8[..32], file_name: u8[..64] },
    ToolConnected { id: u8[..32] },
}

// --- Built-in Default Memories, Tools, Catalog & All 3 Sample Files (Rust L384-475) ---

fn default_memories() -> MemoryNode[..16] {
    var out: MemoryNode[..16] = [];
    out.push(
        memory_node("m1", "Prefers short answers", "You asked for it twice", artifact_chat("Chat · Feedback"))
            .with_tag("Preference")
            .with_stats("Nov 08", 19),
    );
    out.push(
        memory_node("m2", "Product designer at Lumen", "From your profile", artifact_file("maya-cv.pdf"))
            .with_tag("Work")
            .with_stats("Oct 29", 14)
            .with_related_1("m3"),
    );
    out.push(
        memory_node("m3", "Redesign ships Dec 4", "From the kickoff notes", artifact_file("kickoff-notes.docx"))
            .with_tag("Project")
            .with_via("notion")
            .with_stats("Nov 12", 7)
            .with_related_2("m2", "m4"),
    );
    out.push(
        memory_node("m4", "Q4 design budget €48k", "From the budget sheet", artifact_file("budget-q4.xlsx"))
            .with_tag("Finance")
            .with_stats("Nov 11", 5)
            .with_related_1("m3"),
    );
    out
}

fn default_tools() -> MemoryTool[..12] {
    var out: MemoryTool[..12] = [];
    out.push(memory_tool("github", "GitHub", "Read & write", "lumen/web").with_last("Opened PR #482", "42m ago").with_calls(24));
    out.push(memory_tool("linear", "Linear", "Read", "Redesign").with_last("Listed the redesign issues", "3h ago").with_calls(16));
    out.push(memory_tool("notion", "Notion", "Read", "Design wiki").with_last("Read the standup notes", "1d ago").with_calls(11));
    out.push(memory_tool("figma", "Figma", "Read", "Lumen files").with_last("Looked at the latest drafts", "In use").with_calls(9));
    out.push(memory_tool("vercel", "Vercel", "Deploy", "Previews").with_last("Deployed a preview", "2d ago").with_calls(6));
    out
}

fn default_catalog() -> MemoryTool[..8] {
    var out: MemoryTool[..8] = [];
    out.push(memory_tool("slack", "Slack", "Read & post", "#design-ops").with_last("Connected just now", "Just now").with_calls(1));
    out.push(memory_tool("drive", "Google Drive", "Read", "Brand assets").with_last("Indexed 38 files", "Just now").with_calls(1));
    out.push(memory_tool("stripe", "Stripe", "Read", "Subscriptions").with_last("Synced MRR snapshot", "Just now").with_calls(1));
    out
}

fn sample_file_spec(idx: i64) -> const u8[:], const u8[:], const u8[:] {
    let m = idx % 3;
    if m == 0 {
        return "Design system tokens freeze Nov 28", "Extracted from uploaded spec", "tokens-freeze.pdf";
    }
    if m == 1 {
        return "Enterprise SSO launches in Q1", "From roadmap spreadsheet", "q1-roadmap.xlsx";
    }
    return "Copy tone stays crisp and direct", "From brand guidelines", "voice-guide.docx";
}

// --- Stateful MemoryGraph Component Struct & Public API (1:1 Rust Parity) ---

struct MemoryGraph {
    id_str: u8[..48] = [],
    title: u8[..96] = [],
    agent: MemoryAgent = MemoryAgent {},
    memories: MemoryNode[..16] = [],
    tools: MemoryTool[..12] = [],
    catalog: MemoryTool[..8] = [],
    has_using_override: bool = false,
    using_override: IdBuf[..8] = [],
    has_recalling_override: bool = false,
    recalling_override: IdBuf[..8] = [],
    overlay: MemoryGraphOverlay = MemoryGraphOverlay.None,
    last_overlay: MemoryGraphOverlay = MemoryGraphOverlay.None,
    has_hovered_memory: bool = false,
    hovered_memory: u8[..32] = [],
    has_hovered_tool: bool = false,
    hovered_tool: u8[..32] = [],
    mem_page: i64 = 0,
    tool_page: i64 = 0,
    live: bool = true,
    cycle_step: i64 = 0,
    cycle_started: f64 = -1.0,
    has_wash_card: bool = false,
    wash_card_id: u8[..32] = [],
    wash_card_started: f64 = -1.0,
    added_file_seq: i64 = 0,
    boot_at: f64 = -1.0,
    measured_width: f32 = 760.0,
    last_viewport_w: f32 = 0.0,
    has_toast: bool = false,
    toast_msg: u8[..96] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    loading: bool = false,
    empty: bool = false,
    focused_kind: i64 = 0,
    focused_id: u8[..32] = [],
    events_buf: MemoryGraphEvent[..32] = [],
}

fn push_event(mg: MemoryGraph&, ev: MemoryGraphEvent) {
    if mg.events_buf.len < 32 {
        mg.events_buf.push(ev);
    }
}

fn trigger_toast(mg: MemoryGraph&, msg: const u8[:]) {
    let now = kui_ui::now_secs();
    mg.has_toast = true;
    mg.toast_msg = buf96(msg);
    mg.toast_timer = kui::ProToastTimer { started: now, paused: 0.0, hover_start: -1.0 };
}

fn sync_outdated_nodes(memories: MemoryNode[:]) {
    var replaced_ids: IdBuf[..16] = [];
    var idx: i64 = 0;
    while idx < memories.len {
        if memories[idx].has_replaces && memories[idx].replaces.len > 0 {
            push_unique_id(replaced_ids, memories[idx].replaces);
        }
        idx += 1;
    }
    var j: i64 = 0;
    while j < memories.len {
        if id_in_list(replaced_ids, memories[j].id) {
            memories[j].outdated = true;
        }
        j += 1;
    }
}

fn sync_outdated(mg: MemoryGraph&) {
    sync_outdated_nodes(mg.memories);
}

fn new(id_str: const u8[:] = "memory-graph") -> MemoryGraph {
    let now = kui_ui::now_secs();
    var mems = default_memories();
    sync_outdated_nodes(mems);
    MemoryGraph {
        id_str: buf48(if id_str.len > 0 { id_str } else { "memory-graph" }),
        title: buf96("What Assistant knows and can reach"),
        agent: memory_agent("assistant", "Assistant", "Personal assistant"),
        memories: mems,
        tools: default_tools(),
        catalog: default_catalog(),
        has_using_override: false,
        using_override: [],
        has_recalling_override: false,
        recalling_override: [],
        overlay: MemoryGraphOverlay.None,
        last_overlay: MemoryGraphOverlay.None,
        has_hovered_memory: false,
        hovered_memory: [],
        has_hovered_tool: false,
        hovered_tool: [],
        mem_page: 0,
        tool_page: 0,
        live: true,
        cycle_step: 0,
        cycle_started: now,
        has_wash_card: true,
        wash_card_id: buf32("linear"),
        wash_card_started: now,
        added_file_seq: 0,
        boot_at: now,
        measured_width: 760.0,
        last_viewport_w: 0.0,
        has_toast: false,
        toast_msg: [],
        toast_timer: kui::ProToastTimer {},
        loading: false,
        empty: false,
        focused_kind: 0,
        focused_id: [],
        events_buf: [],
    }
}

fn with_title(mg: MemoryGraph, title: const u8[:]) -> MemoryGraph {
    var out = mg;
    out.title = buf96(title);
    out
}

fn with_agent(mg: MemoryGraph, agent: MemoryAgent) -> MemoryGraph {
    var out = mg;
    out.agent = agent;
    out
}

fn with_memories(mg: MemoryGraph, items: const MemoryNode[:]) -> MemoryGraph {
    var out = mg;
    out.memories = [];
    var idx: i64 = 0;
    while idx < items.len && out.memories.len < 16 {
        out.memories.push(items[idx]);
        idx += 1;
    }
    sync_outdated_nodes(out.memories);
    out.mem_page = 0;
    out
}

fn with_tools(mg: MemoryGraph, items: const MemoryTool[:]) -> MemoryGraph {
    var out = mg;
    out.tools = [];
    var idx: i64 = 0;
    while idx < items.len && out.tools.len < 12 {
        out.tools.push(items[idx]);
        idx += 1;
    }
    out.tool_page = 0;
    out
}

fn with_catalog(mg: MemoryGraph, items: const MemoryTool[:]) -> MemoryGraph {
    var out = mg;
    out.catalog = [];
    var idx: i64 = 0;
    while idx < items.len && out.catalog.len < 8 {
        out.catalog.push(items[idx]);
        idx += 1;
    }
    out
}

fn with_using(mg: MemoryGraph, tool_ids: const (const u8[:])[:]) -> MemoryGraph {
    var out = mg;
    out.has_using_override = true;
    out.using_override = [];
    var idx: i64 = 0;
    while idx < tool_ids.len && out.using_override.len < 8 {
        if tool_ids[idx].len > 0 {
            out.using_override.push(id_buf(tool_ids[idx]));
        }
        idx += 1;
    }
    out.live = false;
    out
}

fn with_recalling(mg: MemoryGraph, memory_ids: const (const u8[:])[:]) -> MemoryGraph {
    var out = mg;
    out.has_recalling_override = true;
    out.recalling_override = [];
    var idx: i64 = 0;
    while idx < memory_ids.len && out.recalling_override.len < 8 {
        if memory_ids[idx].len > 0 {
            out.recalling_override.push(id_buf(memory_ids[idx]));
        }
        idx += 1;
    }
    out.live = false;
    out
}

fn with_live(mg: MemoryGraph, live: bool) -> MemoryGraph {
    var out = mg;
    out.live = live;
    out.cycle_started = kui_ui::now_secs();
    out
}

fn with_loading(mg: MemoryGraph, loading: bool) -> MemoryGraph {
    var out = mg;
    out.loading = loading;
    out
}

fn with_empty(mg: MemoryGraph, empty: bool) -> MemoryGraph {
    var out = mg;
    out.empty = empty;
    out
}

fn memory_count(mg: const MemoryGraph&) -> i64 {
    mg.memories.len
}

fn tool_count(mg: const MemoryGraph&) -> i64 {
    mg.tools.len
}

fn active_overlay(mg: const MemoryGraph&) -> MemoryGraphOverlay {
    mg.overlay
}

fn events(mg: const MemoryGraph&) -> const MemoryGraphEvent[:] {
    mg.events_buf
}

fn drain_events(mg: MemoryGraph&) -> MemoryGraphEvent[..32] {
    let out = mg.events_buf;
    mg.events_buf = [];
    out
}

fn set_overlay(mg: MemoryGraph&, next: MemoryGraphOverlay) {
    let resolved = if overlay_eq(mg.overlay, next) { MemoryGraphOverlay.None } else { next };
    if overlay_is_some(resolved) {
        mg.last_overlay = resolved;
    }
    mg.overlay = resolved;
    push_event(mg, MemoryGraphEvent.OverlayChanged { overlay: resolved });
}

fn find_memory_index(memories: const MemoryNode[:], id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < memories.len {
        if bytes_eq(memories[idx].id, id) { return idx; }
        idx += 1;
    }
    -1
}

fn find_tool_index(tools: const MemoryTool[:], id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < tools.len {
        if bytes_eq(tools[idx].id, id) { return idx; }
        idx += 1;
    }
    -1
}

// Toggle a memory or tool directly by ID (eliminates bitmask bugs completely).
// Returns `(enabled, found)` mirroring Rust `Option<bool>`.
fn toggle_node(mg: MemoryGraph&, kind: MemoryNodeKind, id: const u8[:]) -> bool, bool {
    match kind {
        Memory => {
            let idx = find_memory_index(mg.memories, id);
            if idx < 0 { return false, false; }
            mg.memories[idx].disabled = !mg.memories[idx].disabled;
            let enabled = !mg.memories[idx].disabled;
            push_event(mg, MemoryGraphEvent.Toggled { kind: kind, id: buf32(id), enabled: enabled });
            return enabled, true;
        },
        Tool => {
            let idx = find_tool_index(mg.tools, id);
            if idx < 0 { return false, false; }
            mg.tools[idx].disabled = !mg.tools[idx].disabled;
            let enabled = !mg.tools[idx].disabled;
            push_event(mg, MemoryGraphEvent.Toggled { kind: kind, id: buf32(id), enabled: enabled });
            return enabled, true;
        },
    }
}

fn forget_memory(mg: MemoryGraph&, id: const u8[:], zh: bool = false) -> bool {
    let pos = find_memory_index(mg.memories, id);
    if pos < 0 { return false; }
    var kept: MemoryNode[..16] = [];
    var idx: i64 = 0;
    while idx < mg.memories.len {
        if idx != pos {
            kept.push(mg.memories[idx]);
        }
        idx += 1;
    }
    mg.memories = kept;
    sync_outdated(mg);
    if mg.memories.len <= 6 {
        mg.mem_page = 0;
    }
    if overlay_eq(mg.overlay, overlay_memory(id)) {
        mg.overlay = MemoryGraphOverlay.None;
    }
    trigger_toast(mg, tr_zh(zh, "Memory forgotten", "已遗忘该条记忆"));
    push_event(mg, MemoryGraphEvent.MemoryForgotten { id: buf32(id) });
    true
}

fn add_sample_file(mg: MemoryGraph&, zh: bool = false) {
    let fact, src, fname = sample_file_spec(mg.added_file_seq);
    mg.added_file_seq += 1;
    var mem_id_buf: u8[..32] = [];
    format(mem_id_buf, "m-learned-", mg.added_file_seq);
    let node = memory_node(mem_id_buf, fact, src, artifact_file(fname))
        .with_tag("Learned")
        .with_stats("Just now", 1);

    // Insert at front (index 0), preserving up to 16 memories
    var updated: MemoryNode[..16] = [];
    updated.push(node);
    var idx: i64 = 0;
    while idx < mg.memories.len && updated.len < 16 {
        updated.push(mg.memories[idx]);
        idx += 1;
    }
    mg.memories = updated;
    mg.mem_page = 0;
    mg.overlay = MemoryGraphOverlay.None;

    let now = kui_ui::now_secs();
    mg.has_wash_card = true;
    mg.wash_card_id = mem_id_buf;
    mg.wash_card_started = now;
    mg.cycle_started = now;

    var tmsg: u8[..96] = [];
    if zh {
        format(tmsg, "已从文件学习：", fname);
    } else {
        format(tmsg, "Learned from ", fname);
    }
    trigger_toast(mg, tmsg);
    push_event(mg, MemoryGraphEvent.FileAdded { memory_id: mem_id_buf, file_name: buf64(fname) });
}

fn connect_catalog_tool(mg: MemoryGraph&, tool_id: const u8[:], zh: bool = false) -> bool {
    let pos = find_tool_index(mg.catalog, tool_id);
    if pos < 0 { return false; }
    let tool = mg.catalog[pos];
    var rem_cat: MemoryTool[..8] = [];
    var idx: i64 = 0;
    while idx < mg.catalog.len {
        if idx != pos {
            rem_cat.push(mg.catalog[idx]);
        }
        idx += 1;
    }
    mg.catalog = rem_cat;
    if mg.tools.len < 12 {
        mg.tools.push(tool);
    }
    mg.overlay = MemoryGraphOverlay.None;

    let now = kui_ui::now_secs();
    mg.has_wash_card = true;
    mg.wash_card_id = tool.id;
    mg.wash_card_started = now;
    mg.cycle_started = now;

    var tmsg: u8[..96] = [];
    if zh {
        format(tmsg, "已连接 ", tool.name);
    } else {
        format(tmsg, "Connected ", tool.name);
    }
    trigger_toast(mg, tmsg);
    push_event(mg, MemoryGraphEvent.ToolConnected { id: tool.id });
    true
}

// --- Active Using & Recalling Calculation (Skips disabled nodes, matches Rust L885-951) ---

fn collect_enabled_tool_indices(tools: const MemoryTool[:]) -> i64[..12] {
    var out: i64[..12] = [];
    var idx: i64 = 0;
    while idx < tools.len {
        if !tools[idx].disabled { out.push(idx); }
        idx += 1;
    }
    out
}

fn collect_enabled_mem_indices(memories: const MemoryNode[:]) -> i64[..16] {
    var out: i64[..16] = [];
    var idx: i64 = 0;
    while idx < memories.len {
        if !memories[idx].disabled { out.push(idx); }
        idx += 1;
    }
    out
}

fn active_using_and_recalling(mg: const MemoryGraph&) -> IdBuf[..8], IdBuf[..8] {
    var out_using: IdBuf[..8] = [];
    var out_recalling: IdBuf[..8] = [];

    let en_tools = collect_enabled_tool_indices(mg.tools);
    let en_mems = collect_enabled_mem_indices(mg.memories);

    if mg.has_using_override || mg.has_recalling_override {
        if mg.has_using_override {
            var ui_i: i64 = 0;
            while ui_i < mg.using_override.len {
                let tid = mg.using_override[ui_i].val;
                let tpos = find_tool_index(mg.tools, tid);
                if tpos >= 0 && !mg.tools[tpos].disabled && out_using.len < 8 {
                    out_using.push(id_buf(tid));
                }
                ui_i += 1;
            }
        }
        if mg.has_recalling_override {
            var ri_i: i64 = 0;
            while ri_i < mg.recalling_override.len {
                let mid = mg.recalling_override[ri_i].val;
                let mpos = find_memory_index(mg.memories, mid);
                if mpos >= 0 && !mg.memories[mpos].disabled && out_recalling.len < 8 {
                    out_recalling.push(id_buf(mid));
                }
                ri_i += 1;
            }
        }
        return out_using, out_recalling;
    }

    if en_tools.len == 0 && en_mems.len == 0 {
        return out_using, out_recalling;
    }

    let step_mod = mg.cycle_step % 3;
    if step_mod == 0 {
        // Default canonical snapshot: "Using Figma" (or first enabled tool) + recalling first enabled memory
        var picked_t: i64 = -1;
        var ti: i64 = 0;
        while ti < en_tools.len {
            if bytes_eq(mg.tools[en_tools[ti]].id, "figma") {
                picked_t = en_tools[ti];
                break;
            }
            ti += 1;
        }
        if picked_t < 0 && en_tools.len > 0 { picked_t = en_tools[0]; }
        if picked_t >= 0 { out_using.push(id_buf(mg.tools[picked_t].id)); }
        if en_mems.len > 0 { out_recalling.push(id_buf(mg.memories[en_mems[0]].id)); }
        return out_using, out_recalling;
    }

    if step_mod == 1 {
        if en_tools.len > 1 {
            out_using.push(id_buf(mg.tools[en_tools[1]].id));
        } else if en_tools.len == 1 {
            out_using.push(id_buf(mg.tools[en_tools[0]].id));
        }
        var mi: i64 = 0;
        while mi < en_mems.len && mi < 2 {
            out_recalling.push(id_buf(mg.memories[en_mems[mi]].id));
            mi += 1;
        }
        return out_using, out_recalling;
    }

    // step_mod == 2
    var picked_t2: i64 = -1;
    var tk: i64 = 0;
    while tk < en_tools.len {
        if bytes_eq(mg.tools[en_tools[tk]].id, "notion") {
            picked_t2 = en_tools[tk];
            break;
        }
        tk += 1;
    }
    if picked_t2 < 0 && en_tools.len > 0 { picked_t2 = en_tools[0]; }
    if picked_t2 >= 0 { out_using.push(id_buf(mg.tools[picked_t2].id)); }

    var picked_m2: i64 = -1;
    var mk: i64 = 0;
    while mk < en_mems.len {
        let m_ref .= mg.memories[en_mems[mk]];
        if m_ref.has_via && bytes_eq(m_ref.via, "notion") {
            picked_m2 = en_mems[mk];
            break;
        }
        mk += 1;
    }
    if picked_m2 < 0 && en_mems.len > 0 {
        picked_m2 = en_mems[en_mems.len - 1];
    }
    if picked_m2 >= 0 { out_recalling.push(id_buf(mg.memories[picked_m2].id)); }
    return out_using, out_recalling;
}

// --- Localization Helper (Rust memory_graph.rs L953-987 + sample files & relative times) ---

fn localize_text(src: const u8[:], zh: bool) -> const u8[:] {
    if !zh { return src; }
    if bytes_eq(src, "What Assistant knows and can reach") { return "智能助手的记忆与可触达工具"; }
    if bytes_eq(src, "Assistant") { return "智能助手"; }
    if bytes_eq(src, "Personal assistant") { return "个人工作助手"; }
    if bytes_eq(src, "Prefers short answers") { return "偏好简短直接的回答"; }
    if bytes_eq(src, "You asked for it twice") { return "你曾在对话中两次提及"; }
    if bytes_eq(src, "Chat · Feedback") { return "对话 · 反馈"; }
    if bytes_eq(src, "Product designer at Lumen") { return "Lumen 产品设计师"; }
    if bytes_eq(src, "From your profile") { return "提取自个人履历"; }
    if bytes_eq(src, "Redesign ships Dec 4") { return "改版定于 12 月 4 日上线"; }
    if bytes_eq(src, "From the kickoff notes") { return "来自项目启动纪要"; }
    if bytes_eq(src, "Q4 design budget €48k") { return "Q4 设计预算为 €48k"; }
    if bytes_eq(src, "From the budget sheet") { return "来自季度预算表格"; }
    if bytes_eq(src, "Design system tokens freeze Nov 28") { return "设计系统令牌定于 11 月 28 日冻结"; }
    if bytes_eq(src, "Extracted from uploaded spec") { return "提取自上传规范文档"; }
    if bytes_eq(src, "Enterprise SSO launches in Q1") { return "企业单点登录将于 Q1 发布"; }
    if bytes_eq(src, "From roadmap spreadsheet") { return "来自路线图表格"; }
    if bytes_eq(src, "Copy tone stays crisp and direct") { return "文案风格保持利落直接"; }
    if bytes_eq(src, "From brand guidelines") { return "来自品牌语言规范"; }
    if bytes_eq(src, "Read & write") { return "读写"; }
    if bytes_eq(src, "Read") { return "只读"; }
    if bytes_eq(src, "Read & post") { return "读取与发送"; }
    if bytes_eq(src, "Deploy") { return "部署"; }
    if bytes_eq(src, "Opened PR #482") { return "已创建 PR #482"; }
    if bytes_eq(src, "Listed the redesign issues") { return "已列出改版任务单"; }
    if bytes_eq(src, "Read the standup notes") { return "已读取站会纪要"; }
    if bytes_eq(src, "Looked at the latest drafts") { return "已查阅最新设计稿"; }
    if bytes_eq(src, "Deployed a preview") { return "已部署预览环境"; }
    if bytes_eq(src, "Connected just now") { return "刚刚连接"; }
    if bytes_eq(src, "Indexed 38 files") { return "已索引 38 个文件"; }
    if bytes_eq(src, "Synced MRR snapshot") { return "已同步 MRR 快照"; }
    if bytes_eq(src, "Ready to run") { return "随时可用"; }
    if bytes_eq(src, "In use") { return "使用中"; }
    if bytes_eq(src, "Just now") { return "刚刚"; }
    if bytes_eq(src, "42m ago") { return "42分钟前"; }
    if bytes_eq(src, "3h ago") { return "3小时前"; }
    if bytes_eq(src, "1d ago") { return "1天前"; }
    if bytes_eq(src, "2d ago") { return "2天前"; }
    if bytes_eq(src, "1h ago") { return "1小时前"; }
    src
}

// --- Real Vector Artwork & App Marks (Rust memory_graph.rs L97-144) ---

fn app_artwork_el(ui: kui_ui::Ui&, app: const u8[:], side: f32, p: kui::ProPalette) -> kui_ui::El, bool {
    let art = kui::pro_app_artwork(app);
    if art.len > 0 {
        return kui_ui::svg_el(ui, art, side, 24.0, p.ink), true;
    }
    let bm, has_bm = kui::infer_app_brand(app);
    if has_bm {
        return kui::brand_mark_el(ui, bm, side, p.ink), true;
    }
    return kui_ui::div(ui), false;
}

fn artifact_icon(ui: kui_ui::Ui&, art: MemoryArtifact, side: f32, muted: kgpui::Hsla, p: kui::ProPalette) -> kui_ui::El {
    if art.has_app && art.app.len > 0 {
        let mark, ok = app_artwork_el(ui, art.app, side, p);
        if ok { return mark; }
    }
    match art.kind {
        Chat => kui_ui::svg_el(ui, CHAT_BUBBLE_SVG, side, 24.0, muted),
        Email => {
            let mark, ok = app_artwork_el(ui, "gmail", side, p);
            if ok { mark } else { kui::pro_icon(ui, kui::ProIcon.Mail, side, muted) }
        },
        Link => kui::pro_icon(ui, kui::ProIcon.Globe, side, muted),
        File => {
            if ends_with_ci(art.name, ".xlsx") || ends_with_ci(art.name, ".xls") || ends_with_ci(art.name, ".csv") {
                kui_ui::svg_el(ui, EXCEL_SVG, side, 32.0, muted)
            } else if ends_with_ci(art.name, ".docx") || ends_with_ci(art.name, ".doc") {
                kui_ui::svg_el(ui, WORD_SVG, side, 32.0, muted)
            } else if ends_with_ci(art.name, ".pdf") {
                kui_ui::svg_el(ui, PDF_SVG, side, 24.0, muted)
            } else if ends_with_ci(art.name, ".md") {
                let mark, ok = app_artwork_el(ui, "notion", side, p);
                if ok { mark } else { kui::pro_icon(ui, kui::ProIcon.Note, side, muted) }
            } else {
                kui::pro_icon(ui, kui::ProIcon.PageDoc, side, muted)
            }
        },
    }
}

fn tool_mark(ui: kui_ui::Ui&, app: const u8[:], side: f32, p: kui::ProPalette) -> kui_ui::El {
    let mark, ok = app_artwork_el(ui, app, side, p);
    if ok { return mark; }
    let inits = kui::person_initials(app);
    var ch: u8[..4] = [];
    if inits.len > 0 {
        let _, next = kui_ui::utf8_next(inits, 0);
        ch.append(inits[0..next]);
    } else {
        ch.append("T");
    }
    kui_ui::div(ui)
        .size(side)
        .flex_none()
        .rounded(4.0)
        .bg(p.chip)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, ch)
                .text_size(max(9.0, side * 0.62))
                .font_semibold()
                .text_color(p.text),
        )
}

// --- Ring Geometry, Agent Ports & Vector Connector Painters (Rust L480-589 & pro_chrome.rs L3073) ---

fn ring_slot_pos(
    side_right: bool,
    slot: i64,
    stage_w: f32,
    stage_h: f32,
    card_w: f32,
    card_h: f32,
) -> f32, f32 {
    let cy = stage_h * 0.5;
    let scale_x = kui_ui::clamp01((stage_w - 520.0) / 240.0);
    var inset_x: f32 = 4.0;
    var dy: f32 = -50.0;
    if slot == 0 {
        inset_x = 4.0;
        dy = -50.0;
    } else if slot == 1 {
        inset_x = 4.0;
        dy = 50.0;
    } else if slot == 2 {
        inset_x = 10.0 + 26.0 * scale_x;
        dy = -142.0;
    } else if slot == 3 {
        inset_x = 10.0 + 26.0 * scale_x;
        dy = 142.0;
    } else if slot == 4 {
        inset_x = 24.0 + 84.0 * scale_x;
        dy = -234.0;
    } else {
        inset_x = 24.0 + 84.0 * scale_x;
        dy = 234.0;
    }
    let sx = if side_right { max(0.0, stage_w - card_w - inset_x) } else { inset_x };
    let sy = kui_ui::clampf(cy + dy - card_h * 0.5, 4.0, max(4.0, stage_h - card_h - 4.0));
    return sx, sy;
}

fn agent_port_point(
    side_right: bool,
    slot: i64,
    ax: f32,
    ay: f32,
    aw: f32,
    ah: f32,
) -> f32, f32, bool {
    let edge_x = if side_right { ax + aw } else { ax };
    if slot == 0 { return edge_x, ay + ah * 0.38, false; }
    if slot == 1 { return edge_x, ay + ah * 0.62, false; }
    if slot == 2 { return edge_x, ay + ah * 0.18, false; }
    if slot == 3 { return edge_x, ay + ah * 0.82, false; }
    let px_x = if side_right { ax + aw * 0.72 } else { ax + aw * 0.28 };
    if slot == 4 { return px_x, ay, true; }
    return px_x, ay + ah, true;
}

fn paint_ring_port(
    dl: kui_ui::DrawList&,
    pb: kui_ui::PathBuilder&,
    cx: f32,
    cy: f32,
    stroke_col: kgpui::Hsla,
    card_bg: kgpui::Hsla,
) {
    pb.reset();
    pb.add_circle(cx, cy, 3.0, 14);
    pb.fill_into(dl, card_bg);
    pb.reset();
    pb.add_circle(cx, cy, 3.0, 14);
    pb.stroke_into(dl, 1.5, stroke_col, true);
}

fn paint_dashed_segment(
    dl: kui_ui::DrawList&,
    pb: kui_ui::PathBuilder&,
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    color: kgpui::Hsla,
    stroke_w: f32,
) {
    let dx = x1 - x0;
    let dy = y1 - y0;
    let len = sqrt((dx * dx + dy * dy) as f64) as f32;
    if len < 2.0 { return; }
    let step: f32 = 8.0;
    let count = ceil((len / step) as f64) as i64;
    var i: i64 = 0;
    while i < count {
        let t0 = (i * step) / len;
        let t1 = min(1.0, (i * step + 3.5) / len);
        if t1 > t0 {
            pb.reset();
            pb.move_to(kui_ui::point(x0 + dx * t0, y0 + dy * t0));
            pb.line_to(kui_ui::point(x0 + dx * t1, y0 + dy * t1));
            pb.stroke_into(dl, stroke_w, color, true);
        }
        i += 1;
    }
}

// Exact port of Rust `pro_connector_pulse` supporting BOTH `vertical_first = false` and `vertical_first = true`
// with rounded quadratic corners (`r = 8.0`) and glowing tapered pulse trail.
fn paint_mg_connector_pulse(
    dl: kui_ui::DrawList&,
    pb: kui_ui::PathBuilder&,
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    radius: f32,
    vertical_first: bool,
    base_color: kgpui::Hsla,
    pulse_color: kgpui::Hsla,
    has_pulse: bool,
    progress: f32,
    stroke_w: f32,
) {
    var pts: kgpui::Point[..48] = [];
    let steps: i64 = 40;
    if vertical_first {
        let ym = (y0 + y1) * 0.5;
        let dx = x1 - x0;
        let dy1 = ym - y0;
        let dy2 = y1 - ym;
        let r = max(0.0, min(radius, min(abs(dx) * 0.5, min(abs(dy1), abs(dy2)))));
        if r < 1.0 || abs(dx) < 1.0 {
            var i: i64 = 0;
            while i <= steps {
                let t = (i as f32) / steps;
                pts.push(kui_ui::point(x0 + dx * t, y0 + (y1 - y0) * t));
                i += 1;
            }
        } else {
            let sx = signum_f32(dx);
            let sy1 = signum_f32(dy1);
            let sy2 = signum_f32(dy2);
            let bx = x0; let by = ym - sy1 * r;
            let c1x = x0; let c1y = ym;
            let dxp = x0 + sx * r; let dyp = ym;
            let ex = x1 - sx * r; let ey = ym;
            let c2x = x1; let c2y = ym;
            let fx = x1; let fy = ym + sy2 * r;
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
                pts.push(kui_ui::point(dxp + (ex - dxp) * u, ym));
                k2 += 1;
            }
            var k3: i64 = 1;
            while k3 <= 8 {
                let u = (k3 as f32) / 8.0;
                let inv = 1.0 - u;
                pts.push(kui_ui::point(
                    inv * inv * ex + 2.0 * inv * u * c2x + u * u * fx,
                    inv * inv * ey + 2.0 * inv * u * c2y + u * u * fy,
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
            var i: i64 = 0;
            while i <= steps {
                let t = (i as f32) / steps;
                pts.push(kui_ui::point(x0 + (x1 - x0) * t, y0 + dy * t));
                i += 1;
            }
        } else {
            let sy = signum_f32(dy);
            let sx1 = signum_f32(dx1);
            let sx2 = signum_f32(dx2);
            let bx = xm - sx1 * r; let by = y0;
            let c1x = xm; let c1y = y0;
            let dxp = xm; let dyp = y0 + sy * r;
            let ex = xm; let ey = y1 - sy * r;
            let c2x = xm; let c2y = y1;
            let fx = xm + sx2 * r; let fy = y1;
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
                pts.push(kui_ui::point(xm, dyp + (ey - dyp) * u));
                k2 += 1;
            }
            var k3: i64 = 1;
            while k3 <= 8 {
                let u = (k3 as f32) / 8.0;
                let inv = 1.0 - u;
                pts.push(kui_ui::point(
                    inv * inv * ex + 2.0 * inv * u * c2x + u * u * fx,
                    inv * inv * ey + 2.0 * inv * u * c2y + u * u * fy,
                ));
                k3 += 1;
            }
            pts.push(kui_ui::point(x1, y1));
        }
    }

    if pts.len < 2 { return; }
    pb.reset();
    pb.move_to(pts[0]);
    var pi: i64 = 1;
    while pi < pts.len {
        pb.line_to(pts[pi]);
        pi += 1;
    }
    pb.stroke_into(dl, stroke_w, base_color, false);

    if has_pulse {
        let prog = kui_ui::clamp01(progress);
        let total = (pts.len - 1) as f32;
        let head = prog * total;
        let span = max(3.0, total * 0.24);
        var si: i64 = 0;
        while si < pts.len - 1 {
            let mid = (si as f32) + 0.5;
            let dist = abs(mid - head);
            if dist <= span {
                let falloff = kui_ui::clamp01(1.0 - dist / span);
                let alpha = falloff * falloff;
                pb.reset();
                pb.move_to(pts[si]);
                pb.line_to(pts[si + 1]);
                pb.stroke_into(dl, stroke_w + 0.6 * alpha, pulse_color.opacity(alpha), false);
            }
            si += 1;
        }
    }
}

// --- Scoped Tactile Button, Icon Button & Capsule Switch Helpers ---

fn mg_tactile_box(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    radius: f32,
    rest_bg: kgpui::Hsla,
    hov_bg: kgpui::Hsla,
    rest_border: kgpui::Hsla,
    hov_border: kgpui::Hsla,
    is_open: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "tact-hov"), ui.is_hovered(eid));
    let bg_c = kui::pro_mix_color(rest_bg, hov_bg, hov);
    let bdr_c = if is_open { rest_border } else { kui::pro_mix_color(rest_border, hov_border, hov) };
    var box = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .expanded(is_open)
        .rounded(radius)
        .bg(bg_c)
        .hover_bg(hov_bg)
        .cursor_pointer()
        .focus_ring(p.focus);
    if bdr_c.a > 0.001 {
        box = box.border_1().border_color(bdr_c);
    }
    box
}

fn mg_icon_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    icon: kui::ProIcon,
    size_px: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .size(size_px)
        .flex_none()
        .rounded(6.0)
        .bg(kgpui::transparent_black())
        .hover_bg(p.hover)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui::pro_icon(ui, icon, max(12.0, size_px * 0.52), p.muted))
}

fn mg_action_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    has_icon: bool,
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
    small: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let h_px: f32 = if small { 26.0 } else { 32.0 };
    let pad_x: f32 = if small { 9.0 } else { 12.0 };
    let fs: f32 = if small { 12.0 } else { 13.0 };
    let bg_c = match style_kind {
        Primary => p.primary,
        Secondary => p.card,
        Ghost => kgpui::transparent_black(),
        Danger => p.red_soft,
        Subtle => p.subtle,
    };
    let hov_c = match style_kind {
        Primary => kui::pro_mix_color(p.primary, p.on_primary, 0.12),
        Secondary => p.chip_hover,
        Ghost => p.hover,
        Danger => p.red.opacity(0.22),
        Subtle => p.hover,
    };
    let fg_c = match style_kind {
        Primary => p.on_primary,
        Danger => p.red_ink,
        Ghost => p.text,
        _ => p.ink,
    };
    let bc = match style_kind {
        Primary => kgpui::transparent_black(),
        Ghost => kgpui::transparent_black(),
        Danger => p.red.opacity(0.28),
        _ => p.line_strong,
    };
    var btn = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .h(h_px)
        .px_pad(pad_x)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .gap(5.0)
        .rounded(7.0)
        .bg(bg_c)
        .hover_bg(hov_c)
        .cursor_pointer()
        .focus_ring(p.focus);
    if bc.a > 0.001 {
        btn = btn.border_1().border_color(bc);
    }
    if has_icon {
        btn = btn.child(kui::pro_icon(ui, icon, if small { 12.0 } else { 14.0 }, fg_c));
    }
    btn.child(kui_ui::text_el(ui, label).text_size(fs).font_medium().text_color(fg_c).whitespace_nowrap())
}

// Instance-scoped 34x20 capsule switch (state updated BEFORE render for 0-frame lag).
fn mg_pro_switch(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    checked: bool,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let pos = kui::pro_phase(ui, eid_key(eid, "position"), checked, 0.28, 0.28);
    let tint = kui::pro_phase(ui, eid_key(eid, "tint"), checked, 0.22, 0.22);
    let hov = kui::pro_snappy(ui, eid_key(eid, "hover"), ui.is_hovered(eid));
    let pressed = ui.control_pressed(eid) && ui.is_hovered(eid);
    let extra: f32 = if rm { 0.0 } else { 3.5 * kui::pro_snappy(ui, eid_key(eid, "stretch"), pressed) };
    let off_track = if p.dark { kui_ui::rgb(0x3a3a3f) } else { kui_ui::rgb(0xe2e2e2) };
    let off_hover = kui::pro_mix_color(off_track, p.ink, 0.08 * hov);
    let track_bg = kui::pro_mix_color(off_hover, p.primary, tint);
    let thumb_bg = kui::pro_mix_color(kgpui::white(), p.on_primary, tint);
    let thumb_x = 2.0 + pos * (14.0 - extra);

    var thumb = kui_ui::div(ui)
        .absolute()
        .left(thumb_x)
        .top(2.0)
        .w(16.0 + extra)
        .h(16.0)
        .rounded_full()
        .bg(thumb_bg);
    if !p.dark { thumb = thumb.shadow_sm(); }

    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Switch)
        .aria_label(aria)
        .tab_index(0)
        .checked(checked)
        .relative()
        .flex_none()
        .w(34.0)
        .h(20.0)
        .rounded_full()
        .bg(track_bg)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(thumb)
}

// --- Gradient Floor Wash & Visible Slice Helpers ---

fn card_wash_alpha(mg: const MemoryGraph&, cid: const u8[:], now: f64, rm: bool) -> f32 {
    if rm { return 0.0; }
    if mg.has_wash_card && bytes_eq(mg.wash_card_id, cid) {
        let age = (now - mg.wash_card_started) as f32;
        if age >= 0.0 && age < WASH_DURATION_S {
            let env = if age < 0.25 {
                age / 0.25
            } else {
                kui_ui::clamp01(1.0 - (age - 0.25) / 0.75)
            };
            return env * env;
        }
    }
    0.0
}

fn build_shown_memories(memories: const MemoryNode[:], mem_page: i64) -> MemoryNode[..6], bool {
    var out: MemoryNode[..6] = [];
    let overflow = memories.len > 6;
    if memories.len == 0 {
        return out, false;
    }
    let take_n: i64 = if overflow { 5 } else { memories.len };
    let start: i64 = if overflow { (mem_page * 5) % memories.len } else { 0 };
    var idx: i64 = 0;
    while idx < take_n && idx < memories.len {
        let pos = (start + idx) % memories.len;
        out.push(memories[pos]);
        idx += 1;
    }
    return out, overflow;
}

fn build_shown_tools(tools: const MemoryTool[:], tool_page: i64) -> MemoryTool[..6], bool {
    var out: MemoryTool[..6] = [];
    let overflow = tools.len > 6;
    if tools.len == 0 {
        return out, false;
    }
    let take_n: i64 = if overflow { 5 } else { tools.len };
    let start: i64 = if overflow { (tool_page * 5) % tools.len } else { 0 };
    var idx: i64 = 0;
    while idx < take_n && idx < tools.len {
        let pos = (start + idx) % tools.len;
        out.push(tools[pos]);
        idx += 1;
    }
    return out, overflow;
}

// --- Spotlight & Connected-Path Collection (Rust L1904-1943) ---

fn collect_spotlight(
    memories: const MemoryNode[:],
    has_focus_mem: bool,
    focus_mem: const u8[:],
    has_focus_tool: bool,
    focus_tool: const u8[:],
) -> IdBuf[..16], IdBuf[..16] {
    var lit_mems: IdBuf[..16] = [];
    var lit_tools: IdBuf[..16] = [];

    if has_focus_mem && focus_mem.len > 0 {
        push_unique_id(lit_mems, focus_mem);
        let h_idx = find_memory_index(memories, focus_mem);
        if h_idx >= 0 {
            let hm .= memories[h_idx];
            var ri: i64 = 0;
            while ri < hm.related.len {
                push_unique_id(lit_mems, hm.related[ri].val);
                ri += 1;
            }
            if hm.has_replaces && hm.replaces.len > 0 {
                push_unique_id(lit_mems, hm.replaces);
            }
            if hm.has_via && hm.via.len > 0 {
                push_unique_id(lit_tools, hm.via);
            }
        }
        var mi: i64 = 0;
        while mi < memories.len {
            let m_ref .= memories[mi];
            let rep_match = m_ref.has_replaces && bytes_eq(m_ref.replaces, focus_mem);
            let rel_match = id_in_list(m_ref.related, focus_mem);
            if rep_match || rel_match {
                push_unique_id(lit_mems, m_ref.id);
            }
            mi += 1;
        }
    }

    if has_focus_tool && focus_tool.len > 0 {
        push_unique_id(lit_tools, focus_tool);
        var mj: i64 = 0;
        while mj < memories.len {
            let m_ref .= memories[mj];
            if m_ref.has_via && bytes_eq(m_ref.via, focus_tool) {
                push_unique_id(lit_mems, m_ref.id);
            }
            mj += 1;
        }
    }

    return lit_mems, lit_tools;
}

// --- Slot Geometry & Wire Structures ---

struct MemSlotGeom {
    sx: f32 = 0.0,
    sy: f32 = 0.0,
    id: u8[..32] = [],
    hot: bool = false,
    disabled: bool = false,
    outdated: bool = false,
    op: f32 = 1.0,
}

struct ToolSlotGeom {
    sx: f32 = 0.0,
    sy: f32 = 0.0,
    id: u8[..32] = [],
    hot: bool = false,
    disabled: bool = false,
    op: f32 = 1.0,
}

struct HoverLinkGeom {
    ax: f32 = 0.0,
    ay: f32 = 0.0,
    bx: f32 = 0.0,
    by: f32 = 0.0,
    is_rep: bool = false,
}

fn compute_mem_opacities(
    ui: kui_ui::Ui&,
    base: u64,
    shown_memories: const MemoryNode[:],
    has_spotlight: bool,
    lit_mems: const IdBuf[:],
) -> f32[..6] {
    var ops: f32[..6] = [];
    var idx: i64 = 0;
    while idx < shown_memories.len {
        let m_ref .= shown_memories[idx];
        let target_op: f32 = if m_ref.disabled {
            0.38
        } else if has_spotlight {
            if id_in_list(lit_mems, m_ref.id) { 1.0 } else { 0.30 }
        } else {
            1.0
        };
        let op = kui::pro_spring_f32(ui, mem_op_eid(base, m_ref.id), target_op, 0.22);
        ops.push(op);
        idx += 1;
    }
    ops
}

fn compute_tool_opacities(
    ui: kui_ui::Ui&,
    base: u64,
    shown_tools: const MemoryTool[:],
    has_spotlight: bool,
    lit_tools: const IdBuf[:],
) -> f32[..6] {
    var ops: f32[..6] = [];
    var idx: i64 = 0;
    while idx < shown_tools.len {
        let t_ref .= shown_tools[idx];
        let target_op: f32 = if t_ref.disabled {
            0.38
        } else if has_spotlight {
            if id_in_list(lit_tools, t_ref.id) { 1.0 } else { 0.30 }
        } else {
            1.0
        };
        let op = kui::pro_spring_f32(ui, tool_op_eid(base, t_ref.id), target_op, 0.22);
        ops.push(op);
        idx += 1;
    }
    ops
}

fn build_mem_slots(
    shown_memories: const MemoryNode[:],
    mem_ops: const f32[:],
    recalling: const IdBuf[:],
    has_spotlight: bool,
    lit_mems: const IdBuf[:],
    stage_w: f32,
    card_w: f32,
) -> MemSlotGeom[..6] {
    var out: MemSlotGeom[..6] = [];
    var slot: i64 = 0;
    while slot < shown_memories.len {
        let m_ref .= shown_memories[slot];
        let sx, sy = ring_slot_pos(false, slot, stage_w, STAGE_H, card_w, CARD_H);
        let hot = (id_in_list(recalling, m_ref.id) || (has_spotlight && id_in_list(lit_mems, m_ref.id)))
            && !m_ref.disabled;
        let op: f32 = if slot < mem_ops.len { mem_ops[slot] } else { 1.0 };
        out.push(MemSlotGeom {
            sx: sx,
            sy: sy,
            id: m_ref.id,
            hot: hot,
            disabled: m_ref.disabled,
            outdated: m_ref.outdated,
            op: op,
        });
        slot += 1;
    }
    out
}

fn build_tool_slots(
    shown_tools: const MemoryTool[:],
    tool_ops: const f32[:],
    using_ids: const IdBuf[:],
    has_spotlight: bool,
    lit_tools: const IdBuf[:],
    stage_w: f32,
    card_w: f32,
) -> ToolSlotGeom[..6] {
    var out: ToolSlotGeom[..6] = [];
    var slot: i64 = 0;
    while slot < shown_tools.len {
        let t_ref .= shown_tools[slot];
        let sx, sy = ring_slot_pos(true, slot, stage_w, STAGE_H, card_w, CARD_H);
        let hot = (id_in_list(using_ids, t_ref.id) || (has_spotlight && id_in_list(lit_tools, t_ref.id)))
            && !t_ref.disabled;
        let op: f32 = if slot < tool_ops.len { tool_ops[slot] } else { 1.0 };
        out.push(ToolSlotGeom {
            sx: sx,
            sy: sy,
            id: t_ref.id,
            hot: hot,
            disabled: t_ref.disabled,
            op: op,
        });
        slot += 1;
    }
    out
}

fn build_hover_links(
    shown_memories: const MemoryNode[:],
    mem_slots: const MemSlotGeom[:],
    has_focus_mem: bool,
    focus_mem: const u8[:],
) -> HoverLinkGeom[..8] {
    var links: HoverLinkGeom[..8] = [];
    if !has_focus_mem || focus_mem.len == 0 { return links; }
    let h_idx = find_memory_index(shown_memories, focus_mem);
    if h_idx < 0 || h_idx >= mem_slots.len { return links; }
    let ax = mem_slots[h_idx].sx;
    let ay = mem_slots[h_idx].sy + CARD_H * 0.5;
    let hm .= shown_memories[h_idx];
    var j: i64 = 0;
    while j < shown_memories.len && j < mem_slots.len && links.len < 8 {
        if j != h_idx {
            let other .= shown_memories[j];
            let is_rep = (hm.has_replaces && bytes_eq(hm.replaces, other.id))
                || (other.has_replaces && bytes_eq(other.replaces, hm.id));
            let is_rel = id_in_list(hm.related, other.id) || id_in_list(other.related, hm.id);
            if is_rep || is_rel {
                links.push(HoverLinkGeom {
                    ax: ax,
                    ay: ay,
                    bx: mem_slots[j].sx,
                    by: mem_slots[j].sy + CARD_H * 0.5,
                    is_rep: is_rep,
                });
            }
        }
        j += 1;
    }
    links
}

fn paint_stage_wires(
    dl: kui_ui::DrawList&,
    mem_slots: const MemSlotGeom[:],
    tool_slots: const ToolSlotGeom[:],
    hover_links: const HoverLinkGeom[:],
    agent_x: f32,
    agent_y: f32,
    agent_w: f32,
    card_w: f32,
    wire_col: kgpui::Hsla,
    light_blue: kgpui::Hsla,
    amber_col: kgpui::Hsla,
    card_bg: kgpui::Hsla,
    has_pulse: bool,
    pulse_t: f32,
) {
    var pb = kui_ui::PathBuilder { .. };

    // Left memory connectors (agent -> memory card right edge)
    var m_slot: i64 = 0;
    while m_slot < mem_slots.len {
        let ms = mem_slots[m_slot];
        let px_x, px_y, vf = agent_port_point(false, m_slot, agent_x, agent_y, agent_w, AGENT_H);
        let cx = ms.sx + card_w;
        let cy = ms.sy + CARD_H * 0.5;
        if ms.disabled {
            paint_dashed_segment(dl, pb, px_x, px_y, cx, cy, wire_col.opacity(0.28), 1.4);
        } else {
            let base_c = if ms.hot {
                light_blue.opacity(0.85 * ms.op)
            } else if ms.outdated {
                wire_col.opacity(0.45 * ms.op)
            } else {
                wire_col.opacity(wire_col.a * ms.op)
            };
            paint_mg_connector_pulse(
                dl, pb, px_x, px_y, cx, cy,
                8.0, vf, base_c, light_blue.opacity(ms.op),
                has_pulse && ms.hot, pulse_t,
                if ms.hot { 1.75 } else { 1.5 },
            );
        }
        let port_col = if ms.hot { light_blue.opacity(ms.op) } else { wire_col.opacity(wire_col.a * ms.op) };
        paint_ring_port(dl, pb, px_x, px_y, port_col, card_bg);
        m_slot += 1;
    }

    // Right tool connectors (agent -> tool card left edge)
    var t_slot: i64 = 0;
    while t_slot < tool_slots.len {
        let ts = tool_slots[t_slot];
        let px_x, px_y, vf = agent_port_point(true, t_slot, agent_x, agent_y, agent_w, AGENT_H);
        let cx = ts.sx;
        let cy = ts.sy + CARD_H * 0.5;
        if ts.disabled {
            paint_dashed_segment(dl, pb, px_x, px_y, cx, cy, wire_col.opacity(0.28), 1.4);
        } else {
            let base_c = if ts.hot {
                light_blue.opacity(0.85 * ts.op)
            } else {
                wire_col.opacity(wire_col.a * ts.op)
            };
            paint_mg_connector_pulse(
                dl, pb, px_x, px_y, cx, cy,
                8.0, vf, base_c, light_blue.opacity(ts.op),
                has_pulse && ts.hot, pulse_t,
                if ts.hot { 1.75 } else { 1.5 },
            );
        }
        let port_col = if ts.hot { light_blue.opacity(ts.op) } else { wire_col.opacity(wire_col.a * ts.op) };
        paint_ring_port(dl, pb, px_x, px_y, port_col, card_bg);
        t_slot += 1;
    }

    // Outer-left dashed relationship / superseding arcs (amber for replaces, blue for related)
    var li: i64 = 0;
    while li < hover_links.len {
        let lk = hover_links[li];
        let outer_x = max(1.5, min(lk.ax, lk.bx) - 10.0);
        let col = if lk.is_rep { amber_col.opacity(0.75) } else { light_blue.opacity(0.65) };
        paint_dashed_segment(dl, pb, lk.ax, lk.ay, outer_x, lk.ay, col, 1.4);
        paint_dashed_segment(dl, pb, outer_x, lk.ay, outer_x, lk.by, col, 1.4);
        paint_dashed_segment(dl, pb, outer_x, lk.by, lk.bx, lk.by, col, 1.4);
        li += 1;
    }
}

// --- Rolling Header Counter & Header Bar (Rust L1670-1725) ---

fn rolling_count_el(
    ui: kui_ui::Ui&,
    eid: u64,
    count: i64,
    suffix: const u8[:],
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, count);
    let disp = max(0, round(shown) as i64);
    var txt: u8[..40] = [];
    format(txt, disp, suffix);
    kui_ui::div(ui)
        .relative()
        .top(dy)
        .flex_none()
        .child(
            kui_ui::text_el(ui, txt)
                .text_size(12.0)
                .text_color(color)
                .whitespace_nowrap(),
        )
}

fn build_header_bar(
    ui: kui_ui::Ui&,
    base: u64,
    title: const u8[:],
    mem_count: i64,
    tool_count_val: i64,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    let mem_sfx: const u8[:] = if zh {
        " 条记忆"
    } else if mem_count == 1 {
        " memory"
    } else {
        " memories"
    };
    let tool_sfx: const u8[:] = if zh {
        " 个工具"
    } else if tool_count_val == 1 {
        " tool"
    } else {
        " tools"
    };

    kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::text_el(ui, localize_text(title, zh))
                .text_size(13.0)
                .font_medium()
                .text_color(p.strong),
        )
        .child(
            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(10.0)
                .child(rolling_count_el(ui, mem_cnt_eid(base), mem_count, mem_sfx, p.muted))
                .child(rolling_count_el(ui, tool_cnt_eid(base), tool_count_val, tool_sfx, p.muted)),
        )
}

// --- Central Agent Card & Mini Tool Dock (Rust L1727-1869) ---

fn build_mini_dock(
    ui: kui_ui::Ui&,
    tools: const MemoryTool[:],
    using_ids: const IdBuf[:],
    card_bg: kgpui::Hsla,
    light_blue: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var dock = kui_ui::div(ui).flex_row().items_center().gap(5.0);
    let max_dock: i64 = 5;
    var ti: i64 = 0;
    while ti < tools.len && ti < max_dock {
        let t_ref .= tools[ti];
        let on = id_in_list(using_ids, t_ref.id) && !t_ref.disabled;
        let tile_alpha: f32 = if t_ref.disabled { 0.14 } else if on { 1.0 } else { 0.38 };
        let tile_bg = if on { kui::pro_mix_color(card_bg, light_blue, 0.10) } else { card_bg };
        let tile_bdr = if on { light_blue.opacity(0.50) } else { p.line };
        dock = dock.child(
            kui_ui::div(ui)
                .size(22.0)
                .flex_none()
                .rounded(6.0)
                .bg(tile_bg)
                .border_1()
                .border_color(tile_bdr)
                .opacity(tile_alpha)
                .flex_row()
                .items_center()
                .justify_center()
                .child(tool_mark(ui, t_ref.app, 12.0, p)),
        );
        ti += 1;
    }
    if tools.len > max_dock {
        var extra_s: u8[..12] = [];
        format(extra_s, "+", tools.len - max_dock);
        dock = dock.child(
            kui_ui::div(ui)
                .h(22.0)
                .px_pad(5.0)
                .flex_none()
                .rounded(6.0)
                .bg(p.chip)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, extra_s)
                        .text_size(10.0)
                        .font_medium()
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        );
    }
    dock
}

fn build_agent_card(
    ui: kui_ui::Ui&,
    base: u64,
    agent: MemoryAgent,
    tools: const MemoryTool[:],
    using_ids: const IdBuf[:],
    status_line: const u8[:],
    is_busy: bool,
    agent_is_open: bool,
    stacked: bool,
    agent_w: f32,
    card_bg: kgpui::Hsla,
    light_blue: kgpui::Hsla,
    hot_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    let agent_name_loc = localize_text(agent.name, zh);
    let agent_sub_loc = localize_text(agent.subtitle, zh);
    var aria_buf: u8[..160] = [];
    format(aria_buf, agent_name_loc, ", ", agent_sub_loc, " – ", status_line, ". ", tr_zh(zh, "Add files or tools", "点击添加文件或工具"));

    var seed_buf: u8[..96] = [];
    format(seed_buf, agent.id, " ", agent.name, " claude");

    let status_el = if is_busy {
        kui::pro_shimmer_text(ui, agent_st_shim_eid(base), status_line, p.muted, p.strong, 12.0, 16.0)
    } else {
        kui_ui::text_el(ui, status_line)
            .text_size(12.0)
            .line_height(16.0)
            .text_color(p.muted)
            .truncate()
    };

    let hov_bg = kui::pro_mix_color(card_bg, light_blue, if p.dark { 0.05 } else { 0.03 });
    let rest_bdr = if agent_is_open { hot_border } else { p.line_strong };
    var box = mg_tactile_box(ui, agent_btn_eid(base), aria_buf, 8.0, card_bg, hov_bg, rest_bdr, hover_border, agent_is_open, p)
        .h(AGENT_H)
        .p(15.0)
        .shadow(mg_card_shadow(p.dark))
        .flex_col()
        .justify_between()
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(9.0)
                .min_w_0()
                .child(kui::agent_avatar(ui, seed_buf, 30.0, light_blue, is_busy))
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_col()
                        .child(
                            kui_ui::text_el(ui, agent_name_loc)
                                .text_size(13.0)
                                .line_height(18.0)
                                .font_medium()
                                .text_color(p.strong)
                                .truncate(),
                        )
                        .child(
                            kui_ui::div(ui)
                                .w_full()
                                .min_w_0()
                                .overflow_hidden()
                                .child(status_el),
                        ),
                ),
        )
        .child(build_mini_dock(ui, tools, using_ids, card_bg, light_blue, p));

    if stacked {
        box = box.w_full();
    } else {
        box = box.w(agent_w);
    }
    box
}

// --- Memory Card, Tool Card & "+N more · click to cycle" Card (Rust L2011-2256 & L2503-2542) ---

fn build_mem_card(
    ui: kui_ui::Ui&,
    base: u64,
    mem: MemoryNode,
    recalling: const IdBuf[:],
    cur_overlay: MemoryGraphOverlay,
    has_spotlight: bool,
    lit_mems: const IdBuf[:],
    op: f32,
    wash: f32,
    stacked: bool,
    card_w: f32,
    card_bg: kgpui::Hsla,
    hot_bg: kgpui::Hsla,
    light_blue: kgpui::Hsla,
    hot_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    let hot = id_in_list(recalling, mem.id) && !mem.disabled;
    let open = overlay_eq(cur_overlay, overlay_memory(mem.id));
    let linked = has_spotlight && id_in_list(lit_mems, mem.id);
    let bg = if hot { hot_bg } else { card_bg };
    let bdr = if hot || open {
        hot_border
    } else if linked {
        light_blue.opacity(0.45)
    } else {
        p.line
    };
    let hov_bg = kui::pro_mix_color(bg, light_blue, if p.dark { 0.06 } else { 0.035 });

    let m_txt = localize_text(mem.text, zh);
    let m_src = localize_text(mem.source, zh);
    let m_art = localize_text(mem.artifact.name, zh);
    var aria_buf: u8[..160] = [];
    format(aria_buf, m_txt, ", from ", m_art);

    var card = mg_tactile_box(ui, mem_card_eid(base, mem.id), aria_buf, 8.0, bg, hov_bg, bdr, hover_border, open, p)
        .h(CARD_H)
        .px_pad(11.0)
        .relative()
        .overflow_hidden()
        .opacity(op)
        .flex_col()
        .justify_center()
        .gap(2.0);

    if stacked {
        card = card.w_full();
    } else {
        card = card.w(card_w);
    }
    if !p.dark && !mem.outdated {
        card = card.shadow(mg_shadow_xs());
    }

    // Gradient Floor rising bottom linear_gradient wash (1.0s envelope on learned/cycled card)
    if wash > 0.01 {
        card = card.child(
            kui_ui::div(ui)
                .id_u64(mem_wash_eid(base, mem.id))
                .absolute()
                .left(0.0)
                .right(0.0)
                .bottom(0.0)
                .h(CARD_H * 0.78)
                .bg_gradient(light_blue.opacity(0.32 * wash), kgpui::transparent_black(), NEG_FRAC_PI_2),
        );
    }

    card
        .child(
            kui_ui::div(ui)
                .relative()
                .w_full()
                .min_w_0()
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, m_txt)
                        .text_size(13.0)
                        .line_height(18.0)
                        .font_medium()
                        .text_color(if mem.outdated { p.muted } else { p.strong })
                        .truncate(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .relative()
                .w_full()
                .min_w_0()
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, m_src)
                        .text_size(12.0)
                        .line_height(16.0)
                        .text_color(p.muted)
                        .truncate(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .relative()
                .w_full()
                .mt(3.0)
                .h(18.0)
                .flex_row()
                .items_center()
                .gap(6.0)
                .min_w_0()
                .child(
                    kui_ui::div(ui)
                        .flex_none()
                        .opacity(if mem.outdated { 0.45 } else { 1.0 })
                        .child(artifact_icon(ui, mem.artifact, 15.0, p.muted, p)),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, m_art)
                                .text_size(12.0)
                                .line_height(16.0)
                                .text_color(p.text)
                                .truncate(),
                        ),
                ),
        )
}

fn build_tool_card(
    ui: kui_ui::Ui&,
    base: u64,
    tool: MemoryTool,
    using_ids: const IdBuf[:],
    cur_overlay: MemoryGraphOverlay,
    has_spotlight: bool,
    lit_tools: const IdBuf[:],
    op: f32,
    wash: f32,
    stacked: bool,
    card_w: f32,
    card_bg: kgpui::Hsla,
    hot_bg: kgpui::Hsla,
    light_blue: kgpui::Hsla,
    hot_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    let hot = id_in_list(using_ids, tool.id) && !tool.disabled;
    let open = overlay_eq(cur_overlay, overlay_tool(tool.id));
    let linked = has_spotlight && id_in_list(lit_tools, tool.id);
    let bg = if hot { hot_bg } else { card_bg };
    let bdr = if hot || open {
        hot_border
    } else if linked {
        light_blue.opacity(0.45)
    } else {
        p.line
    };
    let hov_bg = kui::pro_mix_color(bg, light_blue, if p.dark { 0.06 } else { 0.035 });

    let when_lbl: const u8[:] = if tool.disabled {
        tr_zh(zh, "Off", "已停用")
    } else if hot {
        tr_zh(zh, "In use", "使用中")
    } else {
        localize_text(tool.when, zh)
    };

    var scope_line: u8[..96] = [];
    format(scope_line, localize_text(tool.access, zh), " · ", tool.scope);
    let note_loc = localize_text(tool.note, zh);

    var aria_buf: u8[..128] = [];
    format(aria_buf, tool.name, ", ", tool.access, ", ", tool.scope);

    var card = mg_tactile_box(ui, tool_card_eid(base, tool.id), aria_buf, 8.0, bg, hov_bg, bdr, hover_border, open, p)
        .h(CARD_H)
        .px_pad(11.0)
        .relative()
        .overflow_hidden()
        .opacity(op)
        .shadow(mg_card_shadow(p.dark))
        .flex_col()
        .justify_center()
        .gap(2.0);

    if stacked {
        card = card.w_full();
    } else {
        card = card.w(card_w);
    }

    // Gradient Floor rising bottom linear_gradient wash (1.0s envelope on connected/cycled card)
    if wash > 0.01 {
        card = card.child(
            kui_ui::div(ui)
                .id_u64(tool_wash_eid(base, tool.id))
                .absolute()
                .left(0.0)
                .right(0.0)
                .bottom(0.0)
                .h(CARD_H * 0.78)
                .bg_gradient(light_blue.opacity(0.30 * wash), kgpui::transparent_black(), NEG_FRAC_PI_2),
        );
    }

    let when_el = if hot {
        kui_ui::div(ui)
            .flex_none()
            .child(kui::pro_shimmer_text(ui, tool_when_eid(base, tool.id), when_lbl, p.muted, p.strong, 11.0, 15.0))
    } else {
        kui_ui::text_el(ui, when_lbl)
            .text_size(11.0)
            .text_color(p.muted)
            .whitespace_nowrap()
            .flex_none()
    };

    card
        .child(
            kui_ui::div(ui)
                .relative()
                .w_full()
                .flex_row()
                .items_center()
                .gap(6.0)
                .min_w_0()
                .child(tool_mark(ui, tool.app, 14.0, p))
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, tool.name)
                                .text_size(13.0)
                                .line_height(18.0)
                                .font_medium()
                                .text_color(p.strong)
                                .truncate(),
                        ),
                )
                .child(when_el),
        )
        .child(
            kui_ui::div(ui)
                .relative()
                .w_full()
                .min_w_0()
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, scope_line)
                        .text_size(12.0)
                        .line_height(16.0)
                        .text_color(p.text)
                        .truncate(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .relative()
                .w_full()
                .min_w_0()
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, note_loc)
                        .text_size(12.0)
                        .line_height(16.0)
                        .text_color(p.muted)
                        .truncate(),
                ),
        )
}

fn build_more_card(
    ui: kui_ui::Ui&,
    eid: u64,
    extra: i64,
    is_tool: bool,
    stacked: bool,
    card_w: f32,
    card_bg: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    var more_lbl: u8[..48] = [];
    if zh {
        if is_tool {
            format(more_lbl, "另外 ", extra, " 个工具 · 点击轮换");
        } else {
            format(more_lbl, "另外 ", extra, " 条记忆 · 点击轮换");
        }
    } else {
        format(more_lbl, "+", extra, " more · click to cycle");
    }

    var btn = mg_tactile_box(ui, eid, more_lbl, 8.0, card_bg, p.hover, p.line, hover_border, false, p)
        .h(CARD_H)
        .px_pad(12.0)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, more_lbl)
                .text_size(12.5)
                .font_medium()
                .text_color(p.text)
                .whitespace_nowrap(),
        );
    if stacked {
        btn = btn.w_full();
    } else {
        btn = btn.w(card_w);
    }
    btn
}

// --- Floating Anchored Popover Builders (272px, `.overlay()`, `pro_phase`, `pro_view_transition`, `shadow_lg()`) ---

fn build_add_menu_body(
    ui: kui_ui::Ui&,
    base: u64,
    catalog: const MemoryTool[:],
    blue_fg: kgpui::Hsla,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    let drop_zone = mg_tactile_box(
        ui,
        add_drop_file_eid(base),
        tr_zh(zh, "Drop a file or browse", "拖入文件或浏览上传"),
        8.0,
        p.chip,
        p.hover,
        p.line_strong,
        p.line_strong,
        false,
        p,
    )
        .w_full()
        .p(10.0)
        .flex_row()
        .items_center()
        .gap(9.0)
        .child(
            kui_ui::div(ui)
                .size(28.0)
                .flex_none()
                .rounded(7.0)
                .bg(p.card)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::pro_icon(ui, kui::ProIcon.Upload, 14.0, blue_fg)),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Drop a file to learn from", "添加文档提取新记忆"))
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.strong),
                )
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Browse sample document →", "选择示例文档导入 →"))
                        .text_size(11.5)
                        .text_color(blue_fg),
                ),
        );

    var cat_col = kui_ui::div(ui).w_full().flex_col().gap(3.0);
    if catalog.len == 0 {
        cat_col = cat_col.child(
            kui_ui::div(ui)
                .py_pad(6.0)
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "All catalog tools connected", "目录工具已全部连接"))
                        .text_size(12.0)
                        .text_color(p.muted),
                ),
        );
    } else {
        var ci: i64 = 0;
        while ci < catalog.len {
            let item .= catalog[ci];
            var sub_s: u8[..96] = [];
            format(sub_s, localize_text(item.access, zh), " · ", item.scope);
            var aria_s: u8[..96] = [];
            format(aria_s, item.name, " · ", item.scope);
            let row = mg_tactile_box(
                ui,
                cat_row_eid(base, item.id),
                aria_s,
                7.0,
                kgpui::transparent_black(),
                p.hover,
                kgpui::transparent_black(),
                kgpui::transparent_black(),
                false,
                p,
            )
                .w_full()
                .px_pad(6.0)
                .py_pad(5.0)
                .flex_row()
                .items_center()
                .gap(9.0)
                .child(kui::pro_app_tile(ui, item.app, 28.0))
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_col()
                        .child(
                            kui_ui::text_el(ui, item.name)
                                .text_size(12.5)
                                .font_medium()
                                .text_color(p.strong)
                                .truncate(),
                        )
                        .child(
                            kui_ui::text_el(ui, sub_s)
                                .text_size(11.5)
                                .text_color(p.muted)
                                .truncate(),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .size(24.0)
                        .flex_none()
                        .rounded(6.0)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui::pro_icon(ui, kui::ProIcon.Plus, 14.0, p.muted)),
                );
            cat_col = cat_col.child(row);
            ci += 1;
        }
    }

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .gap(9.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Add to Assistant", "为智能助手添加知识或工具"))
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.strong),
                )
                .child(mg_icon_btn(ui, close_add_eid(base), tr_zh(zh, "Close", "关闭"), kui::ProIcon.Close, 22.0, p)),
        )
        .child(drop_zone)
        .child(
            kui_ui::div(ui)
                .pt(2.0)
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Connect a tool", "连接外部工具"))
                        .text_size(11.5)
                        .font_medium()
                        .text_color(p.text),
                ),
        )
        .child(cat_col)
}

fn build_mem_detail_body(
    ui: kui_ui::Ui&,
    base: u64,
    mem: MemoryNode,
    recalling: const IdBuf[:],
    blue_fg: kgpui::Hsla,
    blue_soft: kgpui::Hsla,
    rm: bool,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    let is_recalling = id_in_list(recalling, mem.id) && !mem.disabled;
    var chips = kui_ui::div(ui).flex_1().min_w_0().flex_row().flex_wrap().items_center().gap(4.0);
    chips = chips.child(
        kui_ui::div(ui)
            .px_pad(6.0)
            .py_pad(1.0)
            .rounded(5.0)
            .bg(p.chip)
            .child(kui_ui::text_el(ui, mem.tag).text_size(11.0).text_color(p.text).whitespace_nowrap()),
    );
    if is_recalling {
        chips = chips.child(
            kui_ui::div(ui)
                .px_pad(6.0)
                .py_pad(1.0)
                .rounded(5.0)
                .bg(blue_soft)
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Recalled", "正在召回"))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(blue_fg)
                        .whitespace_nowrap(),
                ),
        );
    }
    if mem.outdated {
        chips = chips.child(
            kui_ui::div(ui)
                .px_pad(6.0)
                .py_pad(1.0)
                .rounded(5.0)
                .bg(p.amber_soft)
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Outdated", "已过期"))
                        .text_size(11.0)
                        .text_color(p.amber_ink)
                        .whitespace_nowrap(),
                ),
        );
    }
    if mem.disabled {
        chips = chips.child(
            kui_ui::div(ui)
                .px_pad(6.0)
                .py_pad(1.0)
                .rounded(5.0)
                .bg(p.chip)
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Off", "已停用"))
                        .text_size(11.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        );
    }

    var stats_txt: u8[..64] = [];
    if zh {
        format(stats_txt, "学习于 ", localize_text(mem.learned, zh), " · 已使用 ", mem.uses, " 次");
    } else {
        format(stats_txt, "Learned ", mem.learned, " · ", mem.uses, " uses");
    }

    var via_txt: u8[..64] = [];
    if mem.has_via && mem.via.len > 0 {
        if zh {
            format(via_txt, "来源工具：", mem.via);
        } else {
            format(via_txt, "Via ", mem.via);
        }
    } else {
        via_txt.append(tr_zh(zh, "Direct context", "直接提取"));
    }

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .gap(6.0)
                .child(chips)
                .child(mg_icon_btn(ui, close_mem_eid(base), tr_zh(zh, "Close", "关闭"), kui::ProIcon.Close, 22.0, p)),
        )
        .child(
            kui_ui::text_el(ui, localize_text(mem.text, zh))
                .w_full()
                .text_size(13.0)
                .line_height(18.0)
                .font_medium()
                .text_color(if mem.outdated { p.muted } else { p.strong }),
        )
        .child(
            kui_ui::text_el(ui, localize_text(mem.source, zh))
                .w_full()
                .text_size(12.0)
                .text_color(p.text),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(8.0)
                .py_pad(7.0)
                .rounded(6.0)
                .bg(p.chip)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(artifact_icon(ui, mem.artifact, 20.0, p.muted, p))
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_col()
                        .child(
                            kui_ui::text_el(ui, localize_text(mem.artifact.name, zh))
                                .text_size(12.0)
                                .font_medium()
                                .text_color(p.ink)
                                .truncate(),
                        )
                        .child(
                            kui_ui::text_el(ui, stats_txt)
                                .text_size(11.0)
                                .text_color(p.muted)
                                .truncate(),
                        ),
                ),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .pt(4.0)
                .flex_row()
                .items_center()
                .justify_between()
                .gap(10.0)
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Use this memory", "启用该条记忆"))
                        .text_size(12.0)
                        .text_color(p.ink),
                )
                .child(mg_pro_switch(
                    ui,
                    mem_sw_eid(base, mem.id),
                    tr_zh(zh, "Use this memory", "启用该条记忆"),
                    !mem.disabled,
                    rm,
                    p,
                )),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .pt(8.0)
                .border_t_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::text_el(ui, via_txt)
                        .text_size(11.5)
                        .text_color(p.muted)
                        .truncate(),
                )
                .child(mg_action_btn(
                    ui,
                    mem_forget_eid(base, mem.id),
                    tr_zh(zh, "Forget", "遗忘"),
                    true,
                    kui::ProIcon.Trash,
                    kui::ProBtnStyle.Danger,
                    true,
                    p,
                )),
        )
}

fn build_tool_detail_body(
    ui: kui_ui::Ui&,
    base: u64,
    tool: MemoryTool,
    using_ids: const IdBuf[:],
    blue_fg: kgpui::Hsla,
    blue_soft: kgpui::Hsla,
    rm: bool,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    let is_using = id_in_list(using_ids, tool.id) && !tool.disabled;
    var calls_txt: u8[..64] = [];
    if zh {
        format(calls_txt, "累计调用 ", tool.calls, " 次 · ", localize_text(tool.when, zh));
    } else {
        format(calls_txt, tool.calls, " calls · ", tool.when);
    }
    var scope_txt: u8[..96] = [];
    format(scope_txt, localize_text(tool.access, zh), " · ", tool.scope);

    var hdr = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(kui::pro_app_tile(ui, tool.app, 26.0))
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, tool.name)
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.strong)
                        .truncate(),
                ),
        );
    if is_using {
        hdr = hdr.child(
            kui_ui::div(ui)
                .px_pad(6.0)
                .py_pad(1.0)
                .flex_none()
                .rounded(5.0)
                .bg(blue_soft)
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "In use", "使用中"))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(blue_fg)
                        .whitespace_nowrap(),
                ),
        );
    }
    hdr = hdr.child(mg_icon_btn(ui, close_tool_eid(base), tr_zh(zh, "Close", "关闭"), kui::ProIcon.Close, 22.0, p));

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .gap(8.0)
        .child(hdr)
        .child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(8.0)
                .py_pad(6.0)
                .rounded(6.0)
                .bg(p.chip)
                .flex_col()
                .gap(2.0)
                .child(
                    kui_ui::text_el(ui, scope_txt)
                        .text_size(12.0)
                        .font_medium()
                        .text_color(p.ink),
                )
                .child(
                    kui_ui::text_el(ui, localize_text(tool.note, zh))
                        .text_size(11.5)
                        .text_color(p.muted),
                ),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .pt(2.0)
                .flex_row()
                .items_center()
                .justify_between()
                .gap(10.0)
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Allow tool access", "允许访问此工具"))
                        .text_size(12.0)
                        .text_color(p.ink),
                )
                .child(mg_pro_switch(
                    ui,
                    tool_sw_eid(base, tool.id),
                    tr_zh(zh, "Allow tool access", "允许访问此工具"),
                    !tool.disabled,
                    rm,
                    p,
                )),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .pt(6.0)
                .border_t_1()
                .border_color(p.line)
                .child(
                    kui_ui::text_el(ui, calls_txt)
                        .text_size(11.5)
                        .text_color(p.muted),
                ),
        )
}

fn build_overlay_popover(
    ui: kui_ui::Ui&,
    base: u64,
    ov: MemoryGraphOverlay,
    memories: const MemoryNode[:],
    tools: const MemoryTool[:],
    catalog: const MemoryTool[:],
    using_ids: const IdBuf[:],
    recalling: const IdBuf[:],
    pop_w: f32,
    rm: bool,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El, bool {
    let pop_bg = if p.dark { kui_ui::rgb(0x232327) } else { kui_ui::rgb(0xffffff) };
    let blue_fg = if p.dark { kui_ui::rgb(0x6cbcff) } else { kui_ui::rgb(0x006dcb) };
    let blue_soft = if p.dark {
        kgpui::hsla(207.0 / 360.0, 0.99, 0.65, 0.14)
    } else {
        kgpui::hsla(209.0 / 360.0, 1.0, 0.44, 0.09)
    };

    var has_body = false;
    var body = kui_ui::div(ui);
    match ov {
        None => {},
        AddMenu => {
            body = build_add_menu_body(ui, base, catalog, blue_fg, p, zh);
            has_body = true;
        },
        Memory om => {
            let idx = find_memory_index(memories, om.id);
            if idx >= 0 {
                body = build_mem_detail_body(ui, base, memories[idx], recalling, blue_fg, blue_soft, rm, p, zh);
                has_body = true;
            }
        },
        Tool ot => {
            let idx = find_tool_index(tools, ot.id);
            if idx >= 0 {
                body = build_tool_detail_body(ui, base, tools[idx], using_ids, blue_fg, blue_soft, rm, p, zh);
                has_body = true;
            }
        },
    }

    if !has_body {
        return kui_ui::div(ui), false;
    }

    let card = kui_ui::div(ui)
        .id_u64(pop_card_eid(base))
        .role(kgpui::Role.Group)
        .w(pop_w)
        .p(11.0)
        .rounded(10.0)
        .bg(pop_bg)
        .border_1()
        .border_color(p.line_strong)
        .shadow_lg()
        .child(kui::pro_view_transition(ui, ov_vtx_eid(base), overlay_key_hash(ov), body));
    return card, true;
}

fn find_mem_slot_xy(mem_slots: const MemSlotGeom[:], mid: const u8[:]) -> f32, f32, bool {
    var idx: i64 = 0;
    while idx < mem_slots.len {
        if bytes_eq(mem_slots[idx].id, mid) {
            return mem_slots[idx].sx, mem_slots[idx].sy, true;
        }
        idx += 1;
    }
    return 0.0, 0.0, false;
}

fn find_tool_slot_xy(tool_slots: const ToolSlotGeom[:], tid: const u8[:]) -> f32, f32, bool {
    var idx: i64 = 0;
    while idx < tool_slots.len {
        if bytes_eq(tool_slots[idx].id, tid) {
            return tool_slots[idx].sx, tool_slots[idx].sy, true;
        }
        idx += 1;
    }
    return 0.0, 0.0, false;
}

fn compute_desktop_popover_xy(
    ov: MemoryGraphOverlay,
    mem_slots: const MemSlotGeom[:],
    tool_slots: const ToolSlotGeom[:],
    stage_w: f32,
    agent_y: f32,
    card_w: f32,
) -> f32, f32 {
    match ov {
        AddMenu => {
            return max(8.0, (stage_w - POPOVER_W) * 0.5), min(STAGE_H - 260.0, agent_y + AGENT_H + 10.0);
        },
        Memory om => {
            let sx, sy, found = find_mem_slot_xy(mem_slots, om.id);
            if found {
                let px_x = max(8.0, min(stage_w - 280.0, sx + card_w + 10.0));
                let px_y = kui_ui::clampf(sy, 8.0, STAGE_H - 248.0);
                return px_x, px_y;
            }
            return max(8.0, (stage_w - POPOVER_W) * 0.5), 120.0;
        },
        Tool ot => {
            let sx, sy, found = find_tool_slot_xy(tool_slots, ot.id);
            if found {
                let px_x = max(8.0, min(stage_w - 280.0, sx - 282.0));
                let px_y = kui_ui::clampf(sy, 8.0, STAGE_H - 230.0);
                return px_x, px_y;
            }
            return max(8.0, (stage_w - POPOVER_W) * 0.5), 120.0;
        },
        None => {
            return max(8.0, (stage_w - POPOVER_W) * 0.5), 120.0;
        },
    }
}

// --- Stage Builders (Desktop Ring vs Stacked Mobile < 640px) ---

fn build_desktop_stage(
    ui: kui_ui::Ui&,
    base: u64,
    mg: const MemoryGraph&,
    shown_memories: const MemoryNode[:],
    mem_overflow: bool,
    shown_tools: const MemoryTool[:],
    tool_overflow: bool,
    mem_ops: const f32[:],
    tool_ops: const f32[:],
    using_ids: const IdBuf[:],
    recalling: const IdBuf[:],
    has_spotlight: bool,
    lit_mems: const IdBuf[:],
    lit_tools: const IdBuf[:],
    has_focus_mem: bool,
    focus_mem: const u8[:],
    agent_btn: kui_ui::El,
    stage_w: f32,
    agent_w: f32,
    card_w: f32,
    now: f64,
    has_pulse: bool,
    pulse_t: f32,
    ov_amt: f32,
    active_or_closing_ov: MemoryGraphOverlay,
    card_bg: kgpui::Hsla,
    hot_bg: kgpui::Hsla,
    light_blue: kgpui::Hsla,
    wire_col: kgpui::Hsla,
    hot_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    rm: bool,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    let agent_x = (stage_w - agent_w) * 0.5;
    let agent_y = (STAGE_H - AGENT_H) * 0.5;

    let mem_slots = build_mem_slots(shown_memories, mem_ops, recalling, has_spotlight, lit_mems, stage_w, card_w);
    let tool_slots = build_tool_slots(shown_tools, tool_ops, using_ids, has_spotlight, lit_tools, stage_w, card_w);
    let hover_links = build_hover_links(shown_memories, mem_slots, has_focus_mem, focus_mem);

    var dl = kui_ui::DrawList { .. };
    paint_stage_wires(
        dl, mem_slots, tool_slots, hover_links,
        agent_x, agent_y, agent_w, card_w,
        wire_col, light_blue, p.amber, card_bg,
        has_pulse, pulse_t,
    );

    let wires_el = kui_ui::canvas_el(ui, stage_w, STAGE_H, dl.vertices)
        .id_u64(wires_canvas_eid(base))
        .absolute()
        .left(0.0)
        .top(0.0);

    var stage = kui_ui::div(ui)
        .id_u64(stage_eid(base))
        .w_full()
        .h(STAGE_H)
        .relative()
        .child(wires_el)
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(agent_x)
                .top(agent_y)
                .child(agent_btn),
        );

    var mi: i64 = 0;
    while mi < shown_memories.len && mi < mem_slots.len {
        let mem = shown_memories[mi];
        let ms = mem_slots[mi];
        let wash = card_wash_alpha(mg, mem.id, now, rm);
        let mcard = build_mem_card(
            ui, base, mem, recalling, mg.overlay,
            has_spotlight, lit_mems, ms.op, wash, false, card_w,
            card_bg, hot_bg, light_blue, hot_border, hover_border, p, zh,
        );
        stage = stage.child(
            kui_ui::div(ui)
                .absolute()
                .left(ms.sx)
                .top(ms.sy)
                .child(mcard),
        );
        mi += 1;
    }

    if mem_overflow {
        let sx, sy = ring_slot_pos(false, 5, stage_w, STAGE_H, card_w, CARD_H);
        let extra = max(1, mg.memories.len - shown_memories.len);
        let more_btn = build_more_card(ui, mem_more_eid(base), extra, false, false, card_w, card_bg, hover_border, p, zh);
        stage = stage.child(
            kui_ui::div(ui)
                .absolute()
                .left(sx)
                .top(sy)
                .child(more_btn),
        );
    }

    var ti: i64 = 0;
    while ti < shown_tools.len && ti < tool_slots.len {
        let tool = shown_tools[ti];
        let ts = tool_slots[ti];
        let wash = card_wash_alpha(mg, tool.id, now, rm);
        let tcard = build_tool_card(
            ui, base, tool, using_ids, mg.overlay,
            has_spotlight, lit_tools, ts.op, wash, false, card_w,
            card_bg, hot_bg, light_blue, hot_border, hover_border, p, zh,
        );
        stage = stage.child(
            kui_ui::div(ui)
                .absolute()
                .left(ts.sx)
                .top(ts.sy)
                .child(tcard),
        );
        ti += 1;
    }

    if tool_overflow {
        let sx, sy = ring_slot_pos(true, 5, stage_w, STAGE_H, card_w, CARD_H);
        let extra = max(1, mg.tools.len - shown_tools.len);
        let more_btn = build_more_card(ui, tool_more_eid(base), extra, true, false, card_w, card_bg, hover_border, p, zh);
        stage = stage.child(
            kui_ui::div(ui)
                .absolute()
                .left(sx)
                .top(sy)
                .child(more_btn),
        );
    }

    // Floating anchored `.overlay()` popover (272px, `pro_phase` + `pro_view_transition` + `shadow_lg()`)
    if ov_amt > 0.005 && overlay_is_some(active_or_closing_ov) {
        let pop_el, ok_pop = build_overlay_popover(
            ui, base, active_or_closing_ov,
            mg.memories, mg.tools, mg.catalog,
            using_ids, recalling, POPOVER_W, rm, p, zh,
        );
        if ok_pop {
            let pop_x, pop_y = compute_desktop_popover_xy(
                active_or_closing_ov, mem_slots, tool_slots, stage_w, agent_y, card_w,
            );
            stage = stage.child(
                kui_ui::div(ui)
                    .absolute()
                    .overlay()
                    .left(pop_x)
                    .top(pop_y - 3.0 * (1.0 - ov_amt))
                    .opacity(ov_amt)
                    .child(pop_el),
            );
        }
    }

    stage
}

fn build_stacked_stage(
    ui: kui_ui::Ui&,
    base: u64,
    mg: const MemoryGraph&,
    shown_memories: const MemoryNode[:],
    mem_overflow: bool,
    shown_tools: const MemoryTool[:],
    tool_overflow: bool,
    mem_ops: const f32[:],
    tool_ops: const f32[:],
    using_ids: const IdBuf[:],
    recalling: const IdBuf[:],
    has_spotlight: bool,
    lit_mems: const IdBuf[:],
    lit_tools: const IdBuf[:],
    agent_btn: kui_ui::El,
    stage_w: f32,
    now: f64,
    ov_amt: f32,
    active_or_closing_ov: MemoryGraphOverlay,
    card_bg: kgpui::Hsla,
    hot_bg: kgpui::Hsla,
    light_blue: kgpui::Hsla,
    hot_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    rm: bool,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    var col = kui_ui::div(ui)
        .id_u64(stage_eid(base))
        .w_full()
        .relative()
        .flex_col()
        .gap(12.0)
        .child(agent_btn)
        .child(
            kui_ui::text_el(ui, tr_zh(zh, "Memories", "记忆条目"))
                .text_size(12.0)
                .font_medium()
                .text_color(p.text),
        );

    var mi: i64 = 0;
    while mi < shown_memories.len {
        let mem = shown_memories[mi];
        let op: f32 = if mi < mem_ops.len { mem_ops[mi] } else { 1.0 };
        let wash = card_wash_alpha(mg, mem.id, now, rm);
        col = col.child(build_mem_card(
            ui, base, mem, recalling, mg.overlay,
            has_spotlight, lit_mems, op, wash, true, stage_w,
            card_bg, hot_bg, light_blue, hot_border, hover_border, p, zh,
        ));
        mi += 1;
    }

    if mem_overflow {
        let extra = max(1, mg.memories.len - shown_memories.len);
        col = col.child(build_more_card(ui, mem_more_eid(base), extra, false, true, stage_w, card_bg, hover_border, p, zh));
    }

    col = col.child(
        kui_ui::div(ui)
            .pt(4.0)
            .child(
                kui_ui::text_el(ui, tr_zh(zh, "Connected tools", "已连接工具"))
                    .text_size(12.0)
                    .font_medium()
                    .text_color(p.text),
            ),
    );

    var ti: i64 = 0;
    while ti < shown_tools.len {
        let tool = shown_tools[ti];
        let op: f32 = if ti < tool_ops.len { tool_ops[ti] } else { 1.0 };
        let wash = card_wash_alpha(mg, tool.id, now, rm);
        col = col.child(build_tool_card(
            ui, base, tool, using_ids, mg.overlay,
            has_spotlight, lit_tools, op, wash, true, stage_w,
            card_bg, hot_bg, light_blue, hot_border, hover_border, p, zh,
        ));
        ti += 1;
    }

    if tool_overflow {
        let extra = max(1, mg.tools.len - shown_tools.len);
        col = col.child(build_more_card(ui, tool_more_eid(base), extra, true, true, stage_w, card_bg, hover_border, p, zh));
    }

    // Floating `.overlay()` popover centered cleanly within mobile viewport (zero horizontal overflow & zero layout jump)
    if ov_amt > 0.005 && overlay_is_some(active_or_closing_ov) {
        let pop_w = min(POPOVER_W, max(240.0, stage_w - 16.0));
        let pop_el, ok_pop = build_overlay_popover(
            ui, base, active_or_closing_ov,
            mg.memories, mg.tools, mg.catalog,
            using_ids, recalling, pop_w, rm, p, zh,
        );
        if ok_pop {
            let pop_x = max(4.0, (stage_w - pop_w) * 0.5);
            let pop_y = AGENT_H + 10.0;
            col = col.child(
                kui_ui::div(ui)
                    .absolute()
                    .overlay()
                    .left(pop_x)
                    .top(pop_y - 3.0 * (1.0 - ov_amt))
                    .opacity(ov_amt)
                    .child(pop_el),
            );
        }
    }

    col
}

// --- Loading Skeleton & Empty State Views (Rust L1528-1597) ---

fn build_loading_view(
    ui: kui_ui::Ui&,
    base: u64,
    stage_w: f32,
    elapsed_s: f32,
    rm: bool,
) -> kui_ui::El {
    let phase = elapsed_s * 0.9;
    if !rm {
        ui.request_animation_frame();
    }
    let stacked = stage_w < STACK_BREAKPOINT;
    let head_w = min(260.0, max(160.0, stage_w));

    var body = kui_ui::div(ui);
    if stacked {
        body = kui_ui::div(ui)
            .w_full()
            .flex_col()
            .gap(12.0)
            .child(kui::pro_skeleton_bar_shimmer(ui, stage_w, 100.0, 8.0, phase + 0.1).w_full())
            .child(kui::pro_skeleton_bar_shimmer(ui, stage_w, 74.0, 8.0, phase + 0.2).w_full())
            .child(kui::pro_skeleton_bar_shimmer(ui, stage_w, 74.0, 8.0, phase + 0.3).w_full());
    } else {
        let side_w = min(204.0, max(140.0, (stage_w - 220.0 - 48.0) * 0.5));
        body = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .items_center()
            .justify_between()
            .gap(24.0)
            .child(
                kui_ui::div(ui)
                    .flex_col()
                    .gap(14.0)
                    .child(kui::pro_skeleton_bar_shimmer(ui, side_w, 74.0, 8.0, phase + 0.1))
                    .child(kui::pro_skeleton_bar_shimmer(ui, side_w, 74.0, 8.0, phase + 0.2)),
            )
            .child(kui::pro_skeleton_bar_shimmer(ui, min(220.0, max(160.0, stage_w * 0.30)), 100.0, 8.0, phase + 0.15))
            .child(
                kui_ui::div(ui)
                    .flex_col()
                    .gap(14.0)
                    .child(kui::pro_skeleton_bar_shimmer(ui, side_w, 74.0, 8.0, phase + 0.25))
                    .child(kui::pro_skeleton_bar_shimmer(ui, side_w, 74.0, 8.0, phase + 0.35)),
            );
    }

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .flex_col()
        .gap(16.0)
        .child(kui::pro_skeleton_bar_shimmer(ui, head_w, 18.0, 6.0, phase))
        .child(body)
}

fn build_empty_view(
    ui: kui_ui::Ui&,
    base: u64,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    let cta = mg_action_btn(
        ui,
        restore_mg_eid(base),
        tr_zh(zh, "Load sample graph", "加载示例图谱"),
        false,
        kui::ProIcon.Memory,
        kui::ProBtnStyle.Secondary,
        false,
        p,
    );

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .rounded(12.0)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .shadow(mg_card_shadow(p.dark))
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
                .child(kui::pro_icon(ui, kui::ProIcon.Memory, 18.0, p.muted)),
        )
        .child(
            kui_ui::text_el(ui, tr_zh(zh, "No memories or tools yet", "暂无已保存记忆或工具"))
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(340.0)
                .child(
                    kui_ui::text_el(
                        ui,
                        tr_zh(
                            zh,
                            "Drop a document or connect an integration so the assistant can learn and act.",
                            "上传参考文档或连接外部工具后，助手即可建立上下文记忆。",
                        ),
                    )
                        .text_size(13.0)
                        .line_height(19.0)
                        .text_color(p.muted)
                        .text_center(),
                ),
        )
        .child(kui_ui::div(ui).pt(4.0).child(cta))
}

// --- Interaction, Zero-Lag Mutations, Click-Outside Dismissal & Keyboard Navigation ---

struct FocusTarget {
    kind: i64 = 0, // 0=agent, 1=memory, 2=mem_more, 3=tool, 4=tool_more
    id: u8[..32] = [],
    eid: u64 = 0,
}

fn build_focus_targets(
    base: u64,
    shown_memories: const MemoryNode[:],
    mem_overflow: bool,
    shown_tools: const MemoryTool[:],
    tool_overflow: bool,
) -> FocusTarget[..16] {
    var list: FocusTarget[..16] = [];
    list.push(FocusTarget { kind: 0, id: [], eid: agent_btn_eid(base) });
    var mi: i64 = 0;
    while mi < shown_memories.len && list.len < 16 {
        list.push(FocusTarget {
            kind: 1,
            id: shown_memories[mi].id,
            eid: mem_card_eid(base, shown_memories[mi].id),
        });
        mi += 1;
    }
    if mem_overflow && list.len < 16 {
        list.push(FocusTarget { kind: 2, id: [], eid: mem_more_eid(base) });
    }
    var ti: i64 = 0;
    while ti < shown_tools.len && list.len < 16 {
        list.push(FocusTarget {
            kind: 3,
            id: shown_tools[ti].id,
            eid: tool_card_eid(base, shown_tools[ti].id),
        });
        ti += 1;
    }
    if tool_overflow && list.len < 16 {
        list.push(FocusTarget { kind: 4, id: [], eid: tool_more_eid(base) });
    }
    list
}

fn is_mg_focused(
    ui: const kui_ui::Ui&,
    base: u64,
    mg: const MemoryGraph&,
    targets: const FocusTarget[:],
) -> bool {
    let f = ui.focused_eid;
    if f == 0 || f == base || f == stage_eid(base) || f == pop_card_eid(base)
        || f == add_drop_file_eid(base) || f == close_add_eid(base)
        || f == close_mem_eid(base) || f == close_tool_eid(base)
    {
        return true;
    }
    var ti: i64 = 0;
    while ti < targets.len {
        if f == targets[ti].eid { return true; }
        ti += 1;
    }
    var ci: i64 = 0;
    while ci < mg.catalog.len {
        if f == cat_row_eid(base, mg.catalog[ci].id) { return true; }
        ci += 1;
    }
    var mi: i64 = 0;
    while mi < mg.memories.len {
        if f == mem_sw_eid(base, mg.memories[mi].id) || f == mem_forget_eid(base, mg.memories[mi].id) {
            return true;
        }
        mi += 1;
    }
    var tj: i64 = 0;
    while tj < mg.tools.len {
        if f == tool_sw_eid(base, mg.tools[tj].id) { return true; }
        tj += 1;
    }
    false
}

fn has_mouse_click_outside_bounds(ui: const kui_ui::Ui&, box_b: kui_ui::Bounds) -> bool {
    if box_b.size.width <= 0.0 || box_b.size.height <= 0.0 {
        return false;
    }
    var idx: i64 = 0;
    while idx < ui.events.len {
        let ev = ui.events[idx];
        if ev.kind == kui_ui::UiEventKind.MouseUp && ev.button == 1 {
            let inside = ev.x >= box_b.origin.x
                && ev.x <= box_b.origin.x + box_b.size.width
                && ev.y >= box_b.origin.y
                && ev.y <= box_b.origin.y + box_b.size.height;
            if !inside {
                return true;
            }
        }
        idx += 1;
    }
    false
}

fn update_interactions(
    mg: MemoryGraph&,
    ui: kui_ui::Ui&,
    base: u64,
    shown_memories: const MemoryNode[:],
    mem_overflow: bool,
    shown_tools: const MemoryTool[:],
    tool_overflow: bool,
    zh: bool,
) {
    // 1. Live hover detection on shown memories & tools for connected-path spotlight
    mg.has_hovered_memory = false;
    mg.hovered_memory = [];
    var hm_i: i64 = 0;
    while hm_i < shown_memories.len {
        if ui.is_hovered(mem_card_eid(base, shown_memories[hm_i].id)) {
            mg.has_hovered_memory = true;
            mg.hovered_memory = shown_memories[hm_i].id;
            break;
        }
        hm_i += 1;
    }

    mg.has_hovered_tool = false;
    mg.hovered_tool = [];
    var ht_i: i64 = 0;
    while ht_i < shown_tools.len {
        if ui.is_hovered(tool_card_eid(base, shown_tools[ht_i].id)) {
            mg.has_hovered_tool = true;
            mg.hovered_tool = shown_tools[ht_i].id;
            break;
        }
        ht_i += 1;
    }

    // 2. Popover actions FIRST (so toggle/forget/add/connect apply BEFORE cards/wires render — 0-frame lag!)
    var handled = false;
    match mg.overlay {
        AddMenu => {
            if ui.was_clicked(close_add_eid(base)) {
                set_overlay(mg, overlay_none());
                handled = true;
            } else if ui.was_clicked(add_drop_file_eid(base)) {
                add_sample_file(mg, zh);
                handled = true;
            } else {
                var ci: i64 = 0;
                while ci < mg.catalog.len {
                    let cid = mg.catalog[ci].id;
                    if ui.was_clicked(cat_row_eid(base, cid)) {
                        let _ = connect_catalog_tool(mg, cid, zh);
                        handled = true;
                        break;
                    }
                    ci += 1;
                }
                if !handled && ui.was_clicked(pop_card_eid(base)) {
                    handled = true;
                }
            }
        },
        Memory om => {
            if ui.was_clicked(close_mem_eid(base)) {
                set_overlay(mg, overlay_none());
                handled = true;
            } else if ui.was_clicked(mem_sw_eid(base, om.id)) {
                let _, _ = toggle_node(mg, MemoryNodeKind.Memory, om.id);
                handled = true;
            } else if ui.was_clicked(mem_forget_eid(base, om.id)) {
                let _ = forget_memory(mg, om.id, zh);
                handled = true;
            } else if ui.was_clicked(pop_card_eid(base)) {
                handled = true;
            }
        },
        Tool ot => {
            if ui.was_clicked(close_tool_eid(base)) {
                set_overlay(mg, overlay_none());
                handled = true;
            } else if ui.was_clicked(tool_sw_eid(base, ot.id)) {
                let _, _ = toggle_node(mg, MemoryNodeKind.Tool, ot.id);
                handled = true;
            } else if ui.was_clicked(pop_card_eid(base)) {
                handled = true;
            }
        },
        None => {},
    }

    // 3. Stage card & pagination clicks
    if !handled && ui.was_clicked(agent_btn_eid(base)) {
        mg.focused_kind = 0;
        mg.focused_id = [];
        set_overlay(mg, overlay_add_menu());
        handled = true;
    }

    if !handled {
        var mi: i64 = 0;
        while mi < shown_memories.len {
            let mid = shown_memories[mi].id;
            if ui.was_clicked(mem_card_eid(base, mid)) {
                mg.focused_kind = 1;
                mg.focused_id = mid;
                set_overlay(mg, overlay_memory(mid));
                handled = true;
                break;
            }
            mi += 1;
        }
    }

    if !handled && mem_overflow && ui.was_clicked(mem_more_eid(base)) {
        mg.focused_kind = 2;
        mg.focused_id = [];
        mg.mem_page += 1;
        handled = true;
    }

    if !handled {
        var ti: i64 = 0;
        while ti < shown_tools.len {
            let tid = shown_tools[ti].id;
            if ui.was_clicked(tool_card_eid(base, tid)) {
                mg.focused_kind = 3;
                mg.focused_id = tid;
                set_overlay(mg, overlay_tool(tid));
                handled = true;
                break;
            }
            ti += 1;
        }
    }

    if !handled && tool_overflow && ui.was_clicked(tool_more_eid(base)) {
        mg.focused_kind = 4;
        mg.focused_id = [];
        mg.tool_page += 1;
        handled = true;
    }

    // 4. Click-outside dismissal for open floating popover
    if !handled && overlay_is_some(mg.overlay) {
        let clicked_outside = ui.was_clicked(base)
            || ui.was_clicked(stage_eid(base))
            || has_mouse_click_outside_bounds(ui, ui.bounds_of(pop_card_eid(base)));
        if clicked_outside {
            set_overlay(mg, overlay_none());
            handled = true;
        }
    }

    // 5. Keyboard navigation (`Escape`, `Up`, `Down`, `Return`, `Space`)
    let targets = build_focus_targets(base, shown_memories, mem_overflow, shown_tools, tool_overflow);
    if !is_mg_focused(ui, base, mg, targets) {
        return;
    }

    let key_esc = ui.key_pressed_named("Escape") || ui.key_pressed_named("escape");
    let key_up = ui.key_pressed_named("Up")
        || ui.key_pressed_named("ArrowUp")
        || ui.key_pressed_named("up")
        || ui.key_pressed_named("arrowup");
    let key_down = ui.key_pressed_named("Down")
        || ui.key_pressed_named("ArrowDown")
        || ui.key_pressed_named("down")
        || ui.key_pressed_named("arrowdown");
    let key_activate = ui.key_pressed_named("Return")
        || ui.key_pressed_named("Enter")
        || ui.key_pressed_named("Space")
        || ui.key_pressed_named(" ")
        || ui.key_pressed_named("enter")
        || ui.key_pressed_named("space");

    if key_esc {
        if overlay_is_some(mg.overlay) {
            set_overlay(mg, overlay_none());
            ui.set_focus(base, true);
        }
        return;
    }

    // Sync tracked target from `ui.focused_eid` if user tabbed onto a card
    var cur_idx: i64 = -1;
    var fi: i64 = 0;
    while fi < targets.len {
        if ui.focused_eid == targets[fi].eid {
            cur_idx = fi;
            mg.focused_kind = targets[fi].kind;
            mg.focused_id = targets[fi].id;
            break;
        }
        fi += 1;
    }
    if cur_idx < 0 {
        var fj: i64 = 0;
        while fj < targets.len {
            if targets[fj].kind == mg.focused_kind
                && (targets[fj].kind == 0 || targets[fj].kind == 2 || targets[fj].kind == 4 || bytes_eq(targets[fj].id, mg.focused_id))
            {
                cur_idx = fj;
                break;
            }
            fj += 1;
        }
    }
    if cur_idx < 0 { cur_idx = 0; }

    if (key_up || key_down) && targets.len > 0 {
        let next_idx = if key_down {
            (cur_idx + 1) % targets.len
        } else {
            (cur_idx - 1 + targets.len) % targets.len
        };
        mg.focused_kind = targets[next_idx].kind;
        mg.focused_id = targets[next_idx].id;
        ui.set_focus(targets[next_idx].eid, true);
        return;
    }

    // Fallback activation when focus is on root `base` or no element was clicked via dispatcher
    if !handled && key_activate && targets.len > 0 {
        let tgt = targets[cur_idx];
        if tgt.kind == 0 {
            set_overlay(mg, overlay_add_menu());
        } else if tgt.kind == 1 {
            set_overlay(mg, overlay_memory(tgt.id));
        } else if tgt.kind == 2 {
            mg.mem_page += 1;
        } else if tgt.kind == 3 {
            set_overlay(mg, overlay_tool(tgt.id));
        } else if tgt.kind == 4 {
            mg.tool_page += 1;
        }
    }
}

// --- Main Render Pipeline (1:1 Rust Parity, Zero 1-Frame Lag, Zero Clipping) ---

fn render(mg: MemoryGraph&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion();
    let zh = is_zh(ui);
    let now = kui_ui::now_secs();
    if mg.boot_at < 0.0 || now < mg.boot_at { mg.boot_at = now; }
    if mg.cycle_started < 0.0 || now < mg.cycle_started { mg.cycle_started = now; }
    if mg.has_wash_card && (mg.wash_card_started < 0.0 || now < mg.wash_card_started) {
        mg.wash_card_started = now;
    }
    let elapsed_s: f32 = max(0.0, (now - mg.boot_at) as f32);

    let base = root_eid(mg.id_str);

    // Measure responsive available stage width (`stacked = stage_w < 640.0`)
    let same_vp = mg.last_viewport_w > 0.5 && abs(mg.last_viewport_w - ui.viewport_w) < 0.5;
    mg.last_viewport_w = ui.viewport_w;
    let measured_root_w = ui.bounds_of(base).size.width;
    let stage_w: f32 = if same_vp && measured_root_w > 40.0 {
        max(320.0, min(measured_root_w, ui.viewport_w))
    } else if ui.viewport_w > 40.0 {
        if ui.viewport_w < STACK_BREAKPOINT {
            max(320.0, ui.viewport_w)
        } else {
            min(760.0, ui.viewport_w)
        }
    } else {
        max(320.0, mg.measured_width)
    };
    if abs(stage_w - mg.measured_width) > 1.0 {
        mg.measured_width = stage_w;
        ui.request_animation_frame();
    }
    let stacked = stage_w < STACK_BREAKPOINT;

    // 1. Handle Empty State restore CTA before early returns
    if mg.empty && ui.was_clicked(restore_mg_eid(base)) {
        mg.empty = false;
        mg.memories = default_memories();
        sync_outdated(mg);
        mg.tools = default_tools();
        mg.catalog = default_catalog();
        mg.mem_page = 0;
        mg.tool_page = 0;
        mg.overlay = MemoryGraphOverlay.None;
        mg.cycle_started = now;
        mg.has_wash_card = true;
        mg.wash_card_id = buf32("linear");
        mg.wash_card_started = now;
    }

    // 2. Loading Skeleton State
    if mg.loading {
        return build_loading_view(ui, base, stage_w, elapsed_s, rm);
    }

    // 3. Empty State
    if mg.empty {
        return build_empty_view(ui, base, p, zh);
    }

    // 4. Process ALL pointer, switch, popover, pagination & keyboard interactions BEFORE building visual tree!
    let pre_mems, pre_mem_ov = build_shown_memories(mg.memories, mg.mem_page);
    let pre_tools, pre_tool_ov = build_shown_tools(mg.tools, mg.tool_page);
    update_interactions(mg, ui, base, pre_mems, pre_mem_ov, pre_tools, pre_tool_ov, zh);

    // 5. Live cycle stepping (PAUSES while any overlay is open or under reduced motion!)
    let cycle_age = now - mg.cycle_started;
    if mg.live && !rm && !overlay_is_some(mg.overlay) {
        if cycle_age >= CYCLE_INTERVAL_S {
            mg.cycle_step += 1;
            mg.cycle_started = now;
            let u_next, r_next = active_using_and_recalling(mg);
            if r_next.len > 0 {
                mg.has_wash_card = true;
                mg.wash_card_id = r_next[0].val;
                mg.wash_card_started = now;
            } else if u_next.len > 0 {
                mg.has_wash_card = true;
                mg.wash_card_id = u_next[0].val;
                mg.wash_card_started = now;
            }
        }
        ui.request_animation_frame();
    } else if mg.has_wash_card && ((now - mg.wash_card_started) as f32) < 1.05 && !rm {
        ui.request_animation_frame();
    }

    let has_pulse = !rm;
    let pulse_t: f32 = if rm { 0.0 } else { kui_ui::clamp01(frac_f32(elapsed_s / PULSE_PERIOD_S)) };

    // 6. Compute post-mutation active states, status line, shown slices & hover spotlight
    let using_ids, recalling = active_using_and_recalling(mg);
    let is_busy = using_ids.len > 0 || recalling.len > 0;

    var status_line: u8[..80] = [];
    var set_status = false;
    if using_ids.len > 0 {
        let tidx = find_tool_index(mg.tools, using_ids[0].val);
        if tidx >= 0 {
            if zh {
                format(status_line, "正在调用 ", mg.tools[tidx].name);
            } else {
                format(status_line, "Using ", mg.tools[tidx].name);
            }
            set_status = true;
        }
    }
    if !set_status && recalling.len > 0 {
        if zh {
            format(status_line, "正在召回 ", recalling.len, " 条记忆");
        } else if recalling.len == 1 {
            status_line.append("Recalling 1 memory");
        } else {
            format(status_line, "Recalling ", recalling.len, " memories");
        }
        set_status = true;
    }
    if !set_status {
        status_line.append(localize_text(mg.agent.subtitle, zh));
    }

    let shown_memories, mem_overflow = build_shown_memories(mg.memories, mg.mem_page);
    let shown_tools, tool_overflow = build_shown_tools(mg.tools, mg.tool_page);

    // Connected-path hover / active-overlay spotlight
    var has_focus_mem = mg.has_hovered_memory;
    var focus_mem = mg.hovered_memory;
    if !has_focus_mem {
        match mg.overlay {
            Memory om => {
                has_focus_mem = true;
                focus_mem = om.id;
            },
            _ => {},
        }
    }
    var has_focus_tool = mg.has_hovered_tool;
    var focus_tool = mg.hovered_tool;
    if !has_focus_tool {
        match mg.overlay {
            Tool ot => {
                has_focus_tool = true;
                focus_tool = ot.id;
            },
            _ => {},
        }
    }
    let has_spotlight = has_focus_mem || has_focus_tool;
    let lit_mems, lit_tools = collect_spotlight(mg.memories, has_focus_mem, focus_mem, has_focus_tool, focus_tool);

    let mem_ops = compute_mem_opacities(ui, base, shown_memories, has_spotlight, lit_mems);
    let tool_ops = compute_tool_opacities(ui, base, shown_tools, has_spotlight, lit_tools);

    // 7. Derived Colors (1:1 Rust L1651-1668)
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { kui_ui::rgb(0xffffff) };
    let light_blue = if p.dark { kui_ui::rgb(0x4fb0fe) } else { kui_ui::rgb(0x0190fe) };
    let wire_col = if p.dark { kui_ui::rgba(0x4fb0fe8c) } else { kui_ui::rgb(0x83c7fe) };
    let hot_bg = kui::pro_mix_color(card_bg, light_blue, if p.dark { 0.09 } else { 0.065 });
    let hot_border = light_blue.opacity(0.52);
    let hover_border = p.line_strong;

    let agent_w: f32 = if stacked { stage_w } else { min(220.0, max(186.0, stage_w * 0.30)) };
    let card_w: f32 = if stacked { stage_w } else { kui_ui::clampf((stage_w - agent_w - 92.0) * 0.5, 168.0, 208.0) };

    let top_bar = build_header_bar(ui, base, mg.title, mg.memories.len, mg.tools.len, p, zh);
    let agent_is_open = overlay_eq(mg.overlay, overlay_add_menu());
    let agent_btn = build_agent_card(
        ui, base, mg.agent, mg.tools, using_ids, status_line,
        is_busy, agent_is_open, stacked, agent_w,
        card_bg, light_blue, hot_border, hover_border, p, zh,
    );

    // 8. Popover Presence Phase (`pro_phase` 0.18s enter / 0.13s leave)
    let is_ov_open = overlay_is_some(mg.overlay);
    let active_or_closing_ov = if is_ov_open { mg.overlay } else { mg.last_overlay };
    let ov_amt = kui::pro_phase(ui, ov_pres_eid(base), is_ov_open, 0.18, 0.13);

    // 9. Stage Element (Desktop 564px Ring vs Mobile Stacked)
    let stage_el = if stacked {
        build_stacked_stage(
            ui, base, mg,
            shown_memories, mem_overflow, shown_tools, tool_overflow,
            mem_ops, tool_ops, using_ids, recalling,
            has_spotlight, lit_mems, lit_tools,
            agent_btn, stage_w, now, ov_amt, active_or_closing_ov,
            card_bg, hot_bg, light_blue, hot_border, hover_border, rm, p, zh,
        )
    } else {
        build_desktop_stage(
            ui, base, mg,
            shown_memories, mem_overflow, shown_tools, tool_overflow,
            mem_ops, tool_ops, using_ids, recalling,
            has_spotlight, lit_mems, lit_tools,
            has_focus_mem, focus_mem,
            agent_btn, stage_w, agent_w, card_w, now,
            has_pulse, pulse_t, ov_amt, active_or_closing_ov,
            card_bg, hot_bg, light_blue, wire_col, hot_border, hover_border, rm, p, zh,
        )
    };

    // 10. Root Container (NO `.max_h(486.0).overflow_y_scroll()` clipping!) + Auto-Expiring Floating Toast
    var root_box = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(localize_text(mg.title, zh))
        .tab_index(0)
        .focus_ring(p.focus)
        .w_full()
        .relative()
        .flex_col()
        .gap(12.0)
        .child(top_bar)
        .child(stage_el);

    if mg.has_toast && mg.toast_msg.len > 0 {
        let toast_el = kui::pro_timed_toast(ui, toast_eid(base), mg.toast_timer, mg.toast_msg).overlay();
        let hover_toast = ui.is_hovered(toast_eid(base));
        let toast_age = max(
            0.0,
            ((if hover_toast && mg.toast_timer.hover_start >= 0.0 { mg.toast_timer.hover_start } else { now })
                - mg.toast_timer.started - mg.toast_timer.paused) as f32,
        );
        if toast_age >= 2.60 && !hover_toast {
            mg.has_toast = false;
        }
        root_box = root_box.child(toast_el);
    }

    root_box
}

// Alternate argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, mg: MemoryGraph&) -> kui_ui::El {
    render(mg, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: MemoryGraph[16] = [MemoryGraph {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("memory-graph"); }
    var out: u8[..48] = [];
    format(out, "memory-graph-", slot);
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let mg .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        mg = new(sid);
    }
    mg.render(ui)
}

// Legacy compatibility entrypoint preserving `render_memory_graph(ui, id_name)`.
fn render_memory_graph(ui: kui_ui::Ui&, id_name: const u8[:]) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let mg .= previews[slot];
    if kui_ui::begin_demo(ui, id_name) {
        mg = new(id_name);
    }
    mg.render(ui)
}
