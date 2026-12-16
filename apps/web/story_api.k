// Shared Pure-K Live Story JSON Engine (`story_api`).
// Used identically by both the native HTTP server (`apps/web/server.k`) and the
// browser WebAssembly runtime (`apps/web/wasm.k`), guaranteeing 1:1 behavior (`preview = source`).

namespace story_api;

import std;
import os;
import json;
import kgpui;
import kui;
import kui.engine.color;
import kui.engine.text;
import kui.engine.style;
import kui.engine.state;
import kui.engine.layout;
import kui.engine.draw;
import kui.engine.wasm_bridge;
import kui.foundation.theme;
import kui.foundation.init;
import kui.components.mod;
import kui_story;
import kui_story.host;

fn j_str(obj: json::Node?, key: const u8[:], fallback: const u8[:]) -> const u8[:] {
    let n .= json::member(obj, key);
    let s, ok = json::as_string(n);
    if ok { s } else { fallback }
}

fn j_bool(obj: json::Node?, key: const u8[:], fallback: bool) -> bool {
    let n .= json::member(obj, key);
    let b, ok = json::as_bool(n);
    if ok { b } else { fallback }
}

fn j_f32(obj: json::Node?, key: const u8[:], fallback: f32) -> f32 {
    let n .= json::member(obj, key);
    let v, ok = json::as_f64(n);
    if ok { return v as f32; }
    let vi, oki = json::as_i64(n);
    if oki { return vi; }
    fallback
}

fn j_i32(obj: json::Node?, key: const u8[:], fallback: i32) -> i32 {
    let n .= json::member(obj, key);
    let v, ok = json::as_i64(n);
    if ok { return v as! i32; }
    fallback
}

struct SessionMeta {
    sid: u8[..64] = [],
    story: u8[..64] = [],
    last_used: i64 = 0,
}

fn copy_capped64(dst: u8[..64]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(src.len, 64);
    for i in 0..n { dst.push(src[i]); }
}

fn pick_session6(meta: SessionMeta[6]&, sid: const u8[:], tick: i64) -> i64, bool {
    let slen = min(sid.len, 64);
    let skey = sid[0..slen];
    for i in 0..6 {
        if meta[i].sid.len > 0 && meta[i].sid[..] == skey {
            meta[i].last_used = tick;
            return i, false;
        }
    }
    for i in 0..6 {
        if meta[i].sid.len == 0 {
            copy_capped64(meta[i].sid, skey);
            meta[i].story.resize(0);
            meta[i].last_used = tick;
            return i, true;
        }
    }
    var oldest: i64 = 0;
    for i in 1..6 {
        if meta[i].last_used < meta[oldest].last_used {
            oldest = i;
        }
    }
    copy_capped64(meta[oldest].sid, skey);
    meta[oldest].story.resize(0);
    meta[oldest].last_used = tick;
    return oldest, true;
}

fn pick_session16(meta: SessionMeta[16]&, sid: const u8[:], tick: i64) -> i64, bool {
    let slen = min(sid.len, 64);
    let skey = sid[0..slen];
    for i in 0..16 {
        if meta[i].sid.len > 0 && meta[i].sid[..] == skey {
            meta[i].last_used = tick;
            return i, false;
        }
    }
    for i in 0..16 {
        if meta[i].sid.len == 0 {
            copy_capped64(meta[i].sid, skey);
            meta[i].story.resize(0);
            meta[i].last_used = tick;
            return i, true;
        }
    }
    var oldest: i64 = 0;
    for i in 1..16 {
        if meta[i].last_used < meta[oldest].last_used {
            oldest = i;
        }
    }
    copy_capped64(meta[oldest].sid, skey);
    meta[oldest].story.resize(0);
    meta[oldest].last_used = tick;
    return oldest, true;
}

fn pick_session24(meta: SessionMeta[24]&, sid: const u8[:], tick: i64) -> i64, bool {
    let slen = min(sid.len, 64);
    let skey = sid[0..slen];
    for i in 0..24 {
        if meta[i].sid.len > 0 && meta[i].sid[..] == skey {
            meta[i].last_used = tick;
            return i, false;
        }
    }
    for i in 0..24 {
        if meta[i].sid.len == 0 {
            copy_capped64(meta[i].sid, skey);
            meta[i].story.resize(0);
            meta[i].last_used = tick;
            return i, true;
        }
    }
    var oldest: i64 = 0;
    for i in 1..24 {
        if meta[i].last_used < meta[oldest].last_used {
            oldest = i;
        }
    }
    copy_capped64(meta[oldest].sid, skey);
    meta[oldest].story.resize(0);
    meta[oldest].last_used = tick;
    return oldest, true;
}

fn normalize_key_name(raw: const u8[:]) -> const u8[:] {
    if raw == "Enter" { return "Return"; }
    if raw == "ArrowLeft" { return "Left"; }
    if raw == "ArrowRight" { return "Right"; }
    if raw == "ArrowUp" { return "Up"; }
    if raw == "ArrowDown" { return "Down"; }
    if raw == " " { return "Space"; }
    raw
}

fn render_story_response(
    root_j: json::Node?,
    evicted: bool,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    last_story: u8[..64]&,
    slot: i64,
    resp: u8[>..]&,
) {
    let story_owned = str(kui_story::story_key(j_str(root_j, "story", "gallery")));
    let req_w = max(240.0, min(2400.0, j_f32(root_j, "w", 960.0)));
    let req_h = max(180.0, min(1600.0, j_f32(root_j, "h", 540.0)));
    let gallery = story_owned == "gallery";
    let editable = story_owned == "inbox" || story_owned == "agent-activity" || story_owned == "agent-tasks" || story_owned == "agent-tool-calls" || story_owned == "input" || story_owned == "textarea" || story_owned == "search-field" || story_owned == "password-field" || story_owned == "password-strength";
    let w, scene_height = kui_story::preview_size(story_owned, req_w, req_h);
    // The standalone ButtonGallery fills its own viewport (760x360 on export).
    // The account sheet is attached to the visible viewport, not the scrollable story.
    let h = if gallery || story_owned == "user-menu" { req_h } else { scene_height };
    let dark = j_bool(root_j, "dark", false);
    let zh = j_bool(root_j, "zh", true);
    let accent = j_str(root_j, "accent", "neutral");
    let motion_str = j_str(root_j, "motion", "on");
    let reduced_motion = motion_str == "off";
    let reset = j_bool(root_j, "reset", false) || evicted;

    if reset {
        ui.states.clear();
        ui.text_states.clear();
        ui.root_node = -1;
        ui.kg_state = kgpui::State { .. };
        ui.hovered_eid = 0;
        ui.pressed_eid = 0;
        ui.dragging_eid = 0;
        ui.focused_eid = 0;
        ui.focus_visible = false;
        ui.mouse_down_left = false;
        ui.mouse_down_right = false;
        ui.clear_events();
    }

    kui::reset_theme();
    kui::init(ui);
    if dark { kui::theme_global_mut().set_mode(kui::ThemeMode.Dark); }
    if accent.len > 0 { kui::theme_global_mut().set_accent(kui::accent_by_name(accent)); }
    kui::theme_global_mut().reduced_motion = reduced_motion;
    kui::sync_theme_to_ui(ui);
    ui.chinese = zh;
    ui.preview_slot = slot;
    ui.appearance_request = "";
    ui.account_compact = -1;
    ui.account_appearance = -1;
    if story_owned == "user-menu" {
        ui.account_compact = if j_bool(root_j, "accountCompact", w < 640.0) { 1 } else { 0 };
        let mode = j_str(root_j, "accountAppearance", "");
        if mode.len > 0 { ui.account_appearance = if mode == "light" { 0 } else if mode == "dark" { 1 } else { 2 }; }
    }
    ui.theme_hosted = kui_story::is_theme_story(story_owned) && j_bool(root_j, "themeHost", false);
    ui.theme_request = "";
    ui.theme_transition = "";
    ui.theme_intent = if ui.theme_hosted {
        if j_bool(root_j, "intentDark", dark) { "dark" } else { "light" }
    } else { "" };
    ui.system_dark = j_bool(root_j, "systemDark", dark);
    ui.clipboard_async = true;
    ui.clipboard_pending = false;

    // Ensure previous frame bounds match this story before dispatching pointer events
    let story_changed = last_story[..] != story_owned[..];
    if story_changed || ui.root_node < 0 || reset {
        copy_capped64(last_story, story_owned);
        if story_changed {
            ui.states.clear();
            ui.text_states.clear();
            ui.kg_state = kgpui::State { .. };
            ui.hovered_eid = 0;
            ui.pressed_eid = 0;
            ui.dragging_eid = 0;
            ui.focused_eid = 0;
            ui.focus_visible = false;
            ui.mouse_down_left = false;
            ui.mouse_down_right = false;
            ui.clear_events();
        }
    }

    if reset || story_changed {
        ui.key_press_eid = 0;
        ui.clipboard_owner = 0;
        ui.clipboard_buf.resize(0);
    }
    var host = kui_story::story_host_new(story_owned, false);
    let gallery_id = kui_ui::eid_hash("gallery:clicks");
    if gallery { host.gallery.clicks = ui.state_of(gallery_id).int_val; }
    if story_changed || ui.root_node < 0 || reset {
        ui.clear_events();
        ui.begin_frame(w, h, 1.0);
        let root0 = host.render_story(ui);
        kui_ui::finish_frame(ui, dl, root0.idx);
        ui.clear_events();
    }

    // Ingest events array from browser
    var had_events = false;
    var leave = false;
    var backwards = false;
    let embedded = j_bool(root_j, "embedded", false);
    var needs_settle = false;
    // A click may focus an editor, a key may close it. Apply each transition
    // before routing later input from the same browser request. Adjacent
    // text events can still be consumed as a single UTF-8 edit.
    var pending_action = false;
    var pending_text = false;
    var pending_down = false;
    var breaks: i64[>..] = [];
    let evs .= json::member(root_j, "events");
    if evs {
        var e .= evs.first;
        while e {
            let kind = j_str(e, "type", "");
            let press = kind == "mousedown" || kind == "click" || kind == "keydown";
            // A press and the drag it starts may arrive together. Render the
            // pressed item once before hit-testing the destination.
            let drag_start = pending_down && (kind == "mousemove" || kind == "mouseup");
            let shortcut = (story_owned == "inbox" || story_owned == "agent-activity" || story_owned == "agent-tasks" || story_owned == "agent-tool-calls" || story_owned == "kanban" || story_owned == "workflow-builder") && pending_text && kind == "text";
            if drag_start || shortcut || (press && (pending_action || pending_text)) || (kind == "text" && pending_action) {
                if ui.events.len > 0 && (breaks.len == 0 || breaks[breaks.len - 1] != ui.events.len) {
                    breaks.push(ui.events.len);
                }
                pending_action = false;
                pending_text = false;
            }
            pending_down = kind == "mousedown" && (story_owned == "kanban" || story_owned == "task-board" || story_owned == "workflow-builder" || story_owned == "swipe-actions" || story_owned == "user-menu" || story_owned == "agent-tool-calls" || editable);
            if kind == "mouseup" || kind == "click" || kind == "keydown" { pending_action = true; }
            if kind == "text" { pending_text = true; }
            let ex = j_f32(e, "x", 0.0);
            let ey = j_f32(e, "y", 0.0);
            let time_ms = j_f32(e, "time", -1.0);
            let cancelled = j_bool(e, "cancelled", false);
            if kind == "mousemove" {
                ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: ex, y: ey, time_ms: time_ms, cancelled: cancelled, .. }, "");
                had_events = true;
            } else if kind == "mouseleave" {
                ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: -9999.0, y: -9999.0, .. }, "");
                ui.hovered_eid = 0;
                had_events = true;
            } else if kind == "mousedown" {
                let btn = j_i32(e, "button", 1);
                ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: ex, y: ey, time_ms: time_ms, cancelled: cancelled, .. }, "");
                ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: ex, y: ey, button: btn, clicks: j_i32(e, "clicks", 1), time_ms: time_ms, cancelled: cancelled, shift: j_bool(e, "shift", false), .. }, "");
                had_events = true;
            } else if kind == "mouseup" {
                let btn = j_i32(e, "button", 1);
                ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: ex, y: ey, time_ms: time_ms, cancelled: cancelled, .. }, "");
                ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: ex, y: ey, button: btn, clicks: j_i32(e, "clicks", 1), time_ms: time_ms, cancelled: cancelled, .. }, "");
                had_events = true;
                needs_settle = true;
            } else if kind == "click" {
                ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: ex, y: ey, .. }, "");
                ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: ex, y: ey, button: 1, clicks: 1, .. }, "");
                ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: ex, y: ey, button: 1, clicks: 1, .. }, "");
                had_events = true;
                needs_settle = true;
            } else if kind == "wheel" {
                let dx = j_f32(e, "dx", 0.0);
                let dy = j_f32(e, "dy", 0.0);
                ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: ex, y: ey, .. }, "");
                ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseWheel, x: ex, y: ey, dx: dx, dy: dy, ctrl: j_bool(e, "ctrl", false), meta: j_bool(e, "meta", false), .. }, "");
                had_events = true;
            } else if kind == "copy-result" {
                ui.clipboard_result = if j_bool(e, "ok", false) { 1 } else { -1 };
                needs_settle = true;
            } else if kind == "keyup" {
                ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyUp, .. }, normalize_key_name(j_str(e, "key", "")));
                had_events = true;
            } else if kind == "keydown" {
                let key = normalize_key_name(j_str(e, "key", ""));
                let sh = j_bool(e, "shift", false);
                // FamilyStory's edge focus handles return Tab traversal to the document.
                let count = ui.tab_stops.len;
                let anchor = if ui.tab_anchor != 0 { ui.tab_anchor } else { ui.focused_eid };
                if embedded && key == "Tab" && (count == 0 ||
                    anchor == ui.tab_stops[if sh { 0 } else { count - 1 }]) {
                    ui.clear_focus();
                    ui.key_press_eid = 0;
                    if ui.tab_anchor != 0 {
                        ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, shift: sh, .. }, key);
                        had_events = true;
                    }
                    leave = true;
                    backwards = sh;
                } else {
                    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, shift: sh,
                        ctrl: j_bool(e, "ctrl", false), alt: j_bool(e, "alt", false), meta: j_bool(e, "meta", false), .. }, key);
                    had_events = true;
                }
                needs_settle = true;
            } else if kind == "text" {
                let txt = j_str(e, "text", "");
                if txt.len > 0 {
                    let cp0, nxt0 = kui_ui::utf8_next(txt, 0);
                    if nxt0 == txt.len {
                        ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.TextInput, codepoint: cp0, shift: j_bool(e, "shift", false), .. }, txt);
                    } else if editable {
                        ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.TextInput, .. }, txt);
                    } else {
                        var offset: i64 = 0;
                        while offset < txt.len {
                            let cp, next = kui_ui::utf8_next(txt, offset);
                            ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.TextInput, codepoint: cp, shift: j_bool(e, "shift", false), .. }, txt[offset..next]);
                            offset = next;
                        }
                    }
                    had_events = true;
                    needs_settle = true;
                }
            }
            e .= e.next;
        }
    }

    if breaks.len > 0 && ui.root_node >= 0 {
        // Keep offsets into event_keys valid until the last batch is consumed.
        var pending: kui_ui::UiEvent[>..] = [];
        pending.append(ui.events);
        var start = 0;
        for stop in breaks {
            ui.events.clear();
            ui.events.append(pending[start..stop]);
            kui_ui::dispatch_events(ui);
            ui.begin_frame(w, h, 1.0);
            let intermediate = host.render_story(ui);
            kui_ui::finish_frame(ui, dl, intermediate.idx);
            ui.events_dispatched = false;
            start = stop;
        }
        ui.events.clear();
        ui.events.append(pending[start..]);
    }

    if had_events && ui.root_node >= 0 {
        kui_ui::dispatch_events(ui);
    }

    ui.begin_frame(w, h, 1.0);
    let root1 = host.render_story(ui);
    if leave { ui.clear_focus(); }
    let anim1 = ui.needs_redraw;
    kui_ui::finish_frame(ui, dl, root1.idx);
    ui.clear_events();

    // If a click/key mutated component state, run one immediate settle frame so updated visuals reflect cleanly
    var anim2 = false;
    if needs_settle {
        ui.begin_frame(w, h, 1.0);
        let root2 = host.render_story(ui);
        anim2 = ui.needs_redraw;
        kui_ui::finish_frame(ui, dl, root2.idx);
        ui.clear_events();
    }

    if gallery { ui.state_of(gallery_id).int_val = host.gallery.clicks; }
    var eff_cursor = ui.active_cursor;
    if eff_cursor == kgpui::CursorStyle.Arrow && ui.hovered_eid != 0 {
        for n in ui.nodes {
            if n.eid == ui.hovered_eid && n.style.cursor != kgpui::CursorStyle.Arrow {
                eff_cursor = n.style.cursor;
                break;
            }
        }
    }

    var frame_json: u8[>..] = [];
    kui_ui::drawlist_to_json(dl, frame_json);

    let animating = anim1 || anim2 || ui.needs_redraw;

    resp.resize(0);
    resp.append("{\"cursor\":");
    let cursor_name = if eff_cursor == kgpui::CursorStyle.PointingHand { "pointer" }
        else if eff_cursor == kgpui::CursorStyle.IBeam { "text" }
        else if eff_cursor == kgpui::CursorStyle.ResizeUpDown || eff_cursor == kgpui::CursorStyle.ResizeRow { "ns-resize" }
        else if eff_cursor == kgpui::CursorStyle.ResizeLeftRight { "ew-resize" }
        else { "default" };
    json::format_string(resp, cursor_name);
    // Workspaces may have an editor in both the page and inspector. Report the focused/active editor automatically.
    var candidate: i64 = -1;
    for i in 0..ui.nodes.len {
        let node = ui.nodes[i];
        if node.eid == 0 || !node.style.has_explicit_role { continue; }
        let role = node.style.role;
        if role != kgpui::Role.TextInput && role != kgpui::Role.MultilineTextInput && role != kgpui::Role.SearchInput { continue; }
        if candidate < 0 || ui.is_focused(node.eid) { candidate = i; }
        if ui.is_focused(node.eid) { break; }
    }
    if candidate >= 0 {
        let node = ui.nodes[candidate];
        let b = ui.bounds_of(node.eid);
        format(resp, ",\"editor\":{\"x\":", b.origin.x, ",\"y\":", b.origin.y, ",\"w\":", b.size.width, ",\"h\":", b.size.height,
            ",\"focused\":", if ui.is_focused(node.eid) { "true" } else { "false" }, ",\"label\":");
        json::format_string(resp, ui.node_str(node.aria_offset, node.aria_len));
        resp.push('}');
    }
    resp.append(",\"animating\":");
    resp.append(if animating { "true" } else { "false" });
    if leave {
        resp.append(",\"leave\":");
        resp.append(if backwards { "true" } else { "false" });
    }
    if ui.appearance_request.len > 0 {
        resp.append(",\"preference\":");
        json::format_string(resp, ui.appearance_request);
    }
    if gallery && ui.reduced_motion != reduced_motion {
        resp.append(",\"motionChange\":");
        resp.append(if ui.reduced_motion { "\"off\"" } else { "\"on\"" });
    }
    if ui.theme_hosted {
        let b = ui.bounds_of(kui_ui::eid_hash(story_owned));
        format(resp, ",\"themeTarget\":{\"x\":", b.origin.x, ",\"y\":", b.origin.y, ",\"w\":", b.size.width,
            ",\"h\":", b.size.height, ",\"radius\":", kui::surface_radius(), ",\"mode\":");
        json::format_string(resp, ui.theme_transition);
        resp.push('}');
        if ui.theme_request.len > 0 {
            resp.append(",\"themeChange\":");
            json::format_string(resp, ui.theme_request);
        }
    } else if ui.appearance_request.len > 0 || (ui.dark_mode != dark && (gallery || kui_story::is_theme_story(story_owned))) {
        resp.append(",\"themeChange\":");
        resp.append(if ui.dark_mode { "\"dark\"" } else { "\"light\"" });
    }
    if ui.clipboard_pending {
        resp.append(",\"clipboard\":");
        json::format_string(resp, ui.clipboard_buf);
    }
    resp.append(",\"frame\":");
    resp.append(frame_json);
    resp.push('}');
}
