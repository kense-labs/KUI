// KUI Pure-K Browser WebAssembly Interactive Runtime (`kui_web.wasm`).
// Compiles the exact pure-K KUI registry (all 396 components + `kui_story`) into a
// standalone WASI WebAssembly module executed directly inside the user's browser on
// static hosting (GitHub Pages) with zero backend server required (`preview = source`).

import std;
import os;
import json;
import kgpui;
import kui.engine.path;
import kui.engine.state;
import kui.engine.draw;
import .story_api;

// Fixed-size per-session header (zero dynamic fields inside structs).
struct SlotHdr {
    initialized: bool = false,
    kg_state: kgpui::State = kgpui::State { .. },
    kg_mounted: bool = false,
    kg_session_id: i64 = 0,
    viewport_w: f32 = 720.0,
    viewport_h: f32 = 420.0,
    scale_factor: f32 = 1.0,
    frame_index: i64 = 0,
    needs_redraw: bool = true,
    root_node: i32 = -1,
    mouse_pos: kgpui::Point = kgpui::Point { x: -1000.0, y: -1000.0 },
    pointer_moved_at: f64 = -1.0,
    pointer_gen: i64 = 0,
    mouse_down_left: bool = false,
    mouse_down_right: bool = false,
    hovered_eid: u64 = 0,
    pressed_eid: u64 = 0,
    key_press_eid: u64 = 0,
    dragging_eid: u64 = 0,
    drag_start: kgpui::Point = kgpui::Point { .. },
    focused_eid: u64 = 0,
    focus_visible: bool = false,
    clicked_eid: u64 = 0,
    click_from_keyboard: bool = false,
    right_clicked_eid: u64 = 0,
    double_clicked_eid: u64 = 0,
    active_cursor: kgpui::CursorStyle = kgpui::CursorStyle.Arrow,
    tab_anchor: u64 = 0,
    clipboard_buf: u8[..1024] = [],
    clipboard_owner: u64 = 0,
    clipboard_result: i32 = 0,
    tooltip_text: u8[..256] = [],
    tooltip_pos: kgpui::Point = kgpui::Point { .. },
    has_tooltip: bool = false,
    arena_off: i64 = 0,
    arena_len: i64 = 0,
}

struct SlotKgId { slot: i32 = 0, key: i64 = 0, val: i32 = 0 }
struct SlotNode { slot: i32 = 0, node: kui_ui::UiNode = kui_ui::UiNode {} }
struct SlotState { slot: i32 = 0, key: u64 = 0, val: kui_ui::RetainedState = kui_ui::RetainedState {} }
struct SlotText { slot: i32 = 0, key: u64 = 0, val: u8[..256] = [] }
struct SlotTab { slot: i32 = 0, eid: u64 = 0 }
struct SlotVert { slot: i32 = 0, v: kui_ui::PathVertex = kui_ui::PathVertex { .. } }

var g_req: u8[>..] = [];
var g_res: u8[>..] = [];
var g_meta: story_api::SessionMeta[6] = [story_api::SessionMeta { .. }; 6];
var g_hdrs: SlotHdr[6] = [SlotHdr {}; 6];
var g_kg_ids: SlotKgId[>..] = [];
var g_nodes: SlotNode[>..] = [];
var g_states: SlotState[>..] = [];
var g_texts: SlotText[>..] = [];
var g_tabs: SlotTab[>..] = [];
var g_verts: SlotVert[>..] = [];
var g_arena_pool: u8[>..] = [];
var g_tick: i64 = 0;

fn copy_u8_1024(dst: u8[..1024]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(src.len, 1024);
    for i in 0..n { dst.push(src[i]); }
}

fn copy_u8_256(dst: u8[..256]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(src.len, 256);
    for i in 0..n { dst.push(src[i]); }
}

fn load_slot(slot: i64, ui: kui_ui::Ui&) {
    if slot < 0 || slot >= 6 { return; }
    let s = g_hdrs[slot];
    if !s.initialized { return; }
    let s32 = slot as! i32;
    ui.kg_state = s.kg_state;
    ui.kg_mounted = s.kg_mounted;
    ui.kg_session_id = s.kg_session_id;
    var i: i64 = 0;
    while i < g_kg_ids.len {
        if g_kg_ids[i].slot == s32 {
            let _ = ui.kg_id_to_node.insert(g_kg_ids[i].key, g_kg_ids[i].val);
        }
        i += 1;
    }
    ui.viewport_w = s.viewport_w;
    ui.viewport_h = s.viewport_h;
    ui.scale_factor = s.scale_factor;
    ui.frame_index = s.frame_index;
    ui.needs_redraw = s.needs_redraw;
    ui.root_node = s.root_node;
    i = 0;
    while i < g_nodes.len {
        if g_nodes[i].slot == s32 { ui.nodes.push(g_nodes[i].node); }
        i += 1;
    }
    if s.arena_len > 0 && s.arena_off >= 0 && s.arena_off + s.arena_len <= g_arena_pool.len {
        ui.str_arena.append(g_arena_pool[s.arena_off..(s.arena_off + s.arena_len)]);
    }
    i = 0;
    while i < g_verts.len {
        if g_verts[i].slot == s32 { ui.custom_verts.push(g_verts[i].v); }
        i += 1;
    }
    i = 0;
    while i < g_states.len {
        if g_states[i].slot == s32 {
            let _ = ui.states.insert(g_states[i].key, g_states[i].val);
        }
        i += 1;
    }
    i = 0;
    while i < g_texts.len {
        if g_texts[i].slot == s32 {
            let _ = ui.text_states.insert(g_texts[i].key, g_texts[i].val);
        }
        i += 1;
    }
    ui.mouse_pos = s.mouse_pos;
    ui.pointer_moved_at = s.pointer_moved_at;
    ui.pointer_gen = s.pointer_gen;
    ui.mouse_down_left = s.mouse_down_left;
    ui.mouse_down_right = s.mouse_down_right;
    ui.hovered_eid = s.hovered_eid;
    ui.pressed_eid = s.pressed_eid;
    ui.key_press_eid = s.key_press_eid;
    ui.dragging_eid = s.dragging_eid;
    ui.drag_start = s.drag_start;
    ui.focused_eid = s.focused_eid;
    ui.focus_visible = s.focus_visible;
    ui.clicked_eid = s.clicked_eid;
    ui.click_from_keyboard = s.click_from_keyboard;
    ui.right_clicked_eid = s.right_clicked_eid;
    ui.double_clicked_eid = s.double_clicked_eid;
    ui.active_cursor = s.active_cursor;
    i = 0;
    while i < g_tabs.len {
        if g_tabs[i].slot == s32 { ui.tab_stops.push(g_tabs[i].eid); }
        i += 1;
    }
    ui.tab_anchor = s.tab_anchor;
    ui.clipboard_buf.append(s.clipboard_buf[..]);
    ui.clipboard_owner = s.clipboard_owner;
    ui.clipboard_result = s.clipboard_result;
    ui.tooltip_text.append(s.tooltip_text[..]);
    ui.tooltip_pos = s.tooltip_pos;
    ui.has_tooltip = s.has_tooltip;
}

fn save_slot(slot: i64, ui: const kui_ui::Ui&) {
    if slot < 0 || slot >= 6 { return; }
    let s32 = slot as! i32;

    // Compact g_arena_pool by removing this slot's previous slice and appending the new one.
    let old_off = g_hdrs[slot].arena_off;
    let old_len = g_hdrs[slot].arena_len;
    if old_len > 0 && old_off >= 0 && old_off + old_len <= g_arena_pool.len {
        var next_pool: u8[>..] = [];
        if old_off > 0 { next_pool.append(g_arena_pool[0..old_off]); }
        if old_off + old_len < g_arena_pool.len {
            next_pool.append(g_arena_pool[(old_off + old_len)..g_arena_pool.len]);
        }
        g_arena_pool.resize(0);
        g_arena_pool.append(next_pool);
        for k in 0..6 {
            if k != slot && g_hdrs[k].arena_len > 0 && g_hdrs[k].arena_off > old_off {
                g_hdrs[k].arena_off -= old_len;
            }
        }
    }
    let new_off = g_arena_pool.len;
    g_arena_pool.append(ui.str_arena);

    // Update header scalars
    g_hdrs[slot].initialized = true;
    g_hdrs[slot].kg_state = ui.kg_state;
    g_hdrs[slot].kg_mounted = ui.kg_mounted;
    g_hdrs[slot].kg_session_id = ui.kg_session_id;
    g_hdrs[slot].viewport_w = ui.viewport_w;
    g_hdrs[slot].viewport_h = ui.viewport_h;
    g_hdrs[slot].scale_factor = ui.scale_factor;
    g_hdrs[slot].frame_index = ui.frame_index;
    g_hdrs[slot].needs_redraw = ui.needs_redraw;
    g_hdrs[slot].root_node = ui.root_node;
    g_hdrs[slot].mouse_pos = ui.mouse_pos;
    g_hdrs[slot].pointer_moved_at = ui.pointer_moved_at;
    g_hdrs[slot].pointer_gen = ui.pointer_gen;
    g_hdrs[slot].mouse_down_left = ui.mouse_down_left;
    g_hdrs[slot].mouse_down_right = ui.mouse_down_right;
    g_hdrs[slot].hovered_eid = ui.hovered_eid;
    g_hdrs[slot].pressed_eid = ui.pressed_eid;
    g_hdrs[slot].key_press_eid = ui.key_press_eid;
    g_hdrs[slot].dragging_eid = ui.dragging_eid;
    g_hdrs[slot].drag_start = ui.drag_start;
    g_hdrs[slot].focused_eid = ui.focused_eid;
    g_hdrs[slot].focus_visible = ui.focus_visible;
    g_hdrs[slot].clicked_eid = ui.clicked_eid;
    g_hdrs[slot].click_from_keyboard = ui.click_from_keyboard;
    g_hdrs[slot].right_clicked_eid = ui.right_clicked_eid;
    g_hdrs[slot].double_clicked_eid = ui.double_clicked_eid;
    g_hdrs[slot].active_cursor = ui.active_cursor;
    g_hdrs[slot].tab_anchor = ui.tab_anchor;
    copy_u8_1024(g_hdrs[slot].clipboard_buf, ui.clipboard_buf);
    g_hdrs[slot].clipboard_owner = ui.clipboard_owner;
    g_hdrs[slot].clipboard_result = ui.clipboard_result;
    copy_u8_256(g_hdrs[slot].tooltip_text, ui.tooltip_text);
    g_hdrs[slot].tooltip_pos = ui.tooltip_pos;
    g_hdrs[slot].has_tooltip = ui.has_tooltip;
    g_hdrs[slot].arena_off = new_off;
    g_hdrs[slot].arena_len = ui.str_arena.len;

    // Compact & replace tagged pools for this slot
    var w: i64 = 0;
    var i: i64 = 0;
    while i < g_kg_ids.len {
        if g_kg_ids[i].slot != s32 { g_kg_ids[w] = g_kg_ids[i]; w += 1; }
        i += 1;
    }
    g_kg_ids.resize(w, SlotKgId {});
    i = 0;
    while i < ui.kg_id_to_node.slots.len {
        if ui.kg_id_to_node.slots[i].tag != 0 {
            g_kg_ids.push(SlotKgId { slot: s32, key: ui.kg_id_to_node.slots[i].key, val: ui.kg_id_to_node.slots[i].val });
        }
        i += 1;
    }

    w = 0; i = 0;
    while i < g_nodes.len {
        if g_nodes[i].slot != s32 { g_nodes[w] = g_nodes[i]; w += 1; }
        i += 1;
    }
    g_nodes.resize(w, SlotNode {});
    i = 0;
    while i < ui.nodes.len {
        g_nodes.push(SlotNode { slot: s32, node: ui.nodes[i] });
        i += 1;
    }

    w = 0; i = 0;
    while i < g_verts.len {
        if g_verts[i].slot != s32 { g_verts[w] = g_verts[i]; w += 1; }
        i += 1;
    }
    g_verts.resize(w, SlotVert {});
    i = 0;
    while i < ui.custom_verts.len {
        g_verts.push(SlotVert { slot: s32, v: ui.custom_verts[i] });
        i += 1;
    }

    w = 0; i = 0;
    while i < g_states.len {
        if g_states[i].slot != s32 { g_states[w] = g_states[i]; w += 1; }
        i += 1;
    }
    g_states.resize(w, SlotState {});
    i = 0;
    while i < ui.states.slots.len {
        if ui.states.slots[i].tag != 0 {
            g_states.push(SlotState { slot: s32, key: ui.states.slots[i].key, val: ui.states.slots[i].val });
        }
        i += 1;
    }

    w = 0; i = 0;
    while i < g_texts.len {
        if g_texts[i].slot != s32 { g_texts[w] = g_texts[i]; w += 1; }
        i += 1;
    }
    g_texts.resize(w, SlotText {});
    i = 0;
    while i < ui.text_states.slots.len {
        if ui.text_states.slots[i].tag != 0 {
            g_texts.push(SlotText { slot: s32, key: ui.text_states.slots[i].key, val: ui.text_states.slots[i].val });
        }
        i += 1;
    }

    w = 0; i = 0;
    while i < g_tabs.len {
        if g_tabs[i].slot != s32 { g_tabs[w] = g_tabs[i]; w += 1; }
        i += 1;
    }
    g_tabs.resize(w, SlotTab {});
    i = 0;
    while i < ui.tab_stops.len {
        g_tabs.push(SlotTab { slot: s32, eid: ui.tab_stops[i] });
        i += 1;
    }
}

// Resize and return the request byte buffer pointer so JS can write a UTF-8 JSON request directly.
export raw fn kui_wasm_req_buf(size: i32) -> const u8[:] {
    let cap: i64 = if size > 0 { size } else { 1 };
    g_req.resize(cap, 0);
    g_req[..]
}

// Execute one interactive KUI story step on `g_req[0..req_len]` and return response byte length.
export raw fn kui_wasm_step(req_len: i32) -> i32 {
    var n: i64 = req_len;
    if n < 0 { n = 0; }
    if n > g_req.len { n = g_req.len; }
    var body: u8[>..] = [];
    for i in 0..n { body.push(g_req[i]); }
    g_tick += 1;
    var jnodes: json::Node[>..] = [];
    var jdec: u8[>..] = [];
    let rj, jerr = json::parse(body, jnodes, jdec);
    if jerr.len > 0 || !rj {
        g_res.resize(0);
        g_res.append("{\"error\":\"invalid json\"}");
        return g_res.len as! i32;
    }
    let st_name = story_api::j_str(rj, "story", "gallery");
    let sid_raw = story_api::j_str(rj, "sid", "");
    let sid_key = if sid_raw.len > 0 { str(sid_raw) } else { str("default:", st_name) };
    let slot, evicted = story_api::pick_session6(g_meta, sid_key, g_tick);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { vec_only: true, record_vec: true, .. };
    var last_story: u8[..64] = g_meta[slot].story;
    if !evicted { load_slot(slot, ui); }

    var resp: u8[>..] = [];
    story_api::render_story_response(rj, evicted, ui, dl, last_story, slot, resp);

    g_meta[slot].story = last_story;
    save_slot(slot, ui);
    g_res.resize(0);
    g_res.append(resp);
    g_res.len as! i32
}

// Return the response byte buffer slice populated by `kui_wasm_step`.
export raw fn kui_wasm_res_buf() -> const u8[:] {
    g_res[..]
}

fn main() {
    g_req.resize(4096, 0);
    g_res.resize(0);
    if g_tick < 0 {
        let _ = kui_wasm_step(0);
    }
}
