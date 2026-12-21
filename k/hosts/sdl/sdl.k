namespace sdl;
import kgpui;
import kgpui.desktop;
import gfx;
import std;
let MINIMIZE:      i32 = 24;
let RESTORE:       i32 = 25;
let OCCLUDE:       i32 = 26;
let WAKE:          i32 = 23;
let DROP_BEGIN:    i32 = 14;
let DROP_POSITION: i32 = 15;
let DROP_TEXT:     i32 = 16;
let DROP_FILE:     i32 = 17;
let DROP_COMPLETE: i32 = 18;
let TOUCH_BEGIN:   i32 = 19;
let TOUCH_MOVE:    i32 = 20;
let TOUCH_END:     i32 = 21;
let TOUCH_CANCEL:  i32 = 22;
let NONE:          i32 = 0;
let QUIT:          i32 = 1;
let CLOSE:         i32 = 2;
let FOCUSED:       i32 = 3;
let BLUR:          i32 = 4;
let EXPOSE:        i32 = 5;
let MOVE:          i32 = 6;
let DOWN:          i32 = 7;
let UP:            i32 = 8;
let WHEEL:         i32 = 9;
let KEY_DOWN:      i32 = 10;
let KEY_UP:        i32 = 11;
let TEXT:          i32 = 12;
let COMPOSITION:   i32 = 13;

extern fn open_surface(title: const u8[:], width: i32, height: i32, hidden: bool) -> u32 = "kg_window_open";
extern fn close_surface(id: u32) = "kg_window_close";
extern fn present_surface(id: u32, rgba: const u8[:], width: i32, height: i32) -> bool = "kg_window_present";
struct Event { id: u32, kind: i32, x: f32, y: f32, key: i32, mods: i32, device: u64, finger: u64 }
extern fn poll(event: Event&, text: u8[>..]&, wait_ms: i32) -> bool = "kg_window_poll";
extern fn text_input(id: u32, enable: bool) -> bool = "kg_window_input";
struct Surface { id: u32, owner: kgpui::Entity<kgpui::Window>, x: f32, y: f32 }
fn open<G>(app: kgpui::App<G>&, root: i64, title: const u8[:], width: i32, height: i32, hidden: bool) -> Surface {
    if app.stopped || root <= 0 { return Surface { .. }; }
    let id = open_surface(title, width, height, hidden);
    if id == 0 { return Surface { .. }; }
    Surface { id, app.open_window(root), -1, -1 }
}
fn close<G>(s: Surface&, app: kgpui::App<G>&) {
    if s.id == 0 { return; }
    let closed = app.close_window(s.owner);
    close_surface(s.id);
    s.id = 0;
}
fn obscures(event: Event) -> bool { event.kind == MINIMIZE || event.kind == OCCLUDE }
fn visibility_event<G>(s: Surface, app: kgpui::App<G>&, event: Event) -> bool {
    if s.id == 0 || event.id != s.id { return false; }
    if event.kind == MINIMIZE { return app.visibility(s.owner, kgpui::WindowChange.Minimize); }
    if event.kind == RESTORE { return app.visibility(s.owner, kgpui::WindowChange.Restore); }
    if event.kind == OCCLUDE { return app.visibility(s.owner, kgpui::WindowChange.Occlude); }
    if event.kind == EXPOSE { return app.visibility(s.owner, kgpui::WindowChange.Expose); }
    false
}
fn send<G>(s: Surface&, app: kgpui::App<G>&, tree: kgpui::Tree&, e: Event) -> i64 {
    if s.id == 0 || s.id != e.id || !kgpui::valid(app.entries, s.owner) { return 0; }
    if s.visibility_event(app, e) { if e.obscures() { s.x = -1; s.y = -1; } return 0; }
    if e.kind >= DROP_BEGIN { return 0; }
    if e.kind == CLOSE { s.close(app); return 0; }
    if !app.drawable_window(s.owner) { return 0; }
    if e.kind == FOCUSED || e.kind == DOWN { let activated = app.activate_window(s.owner); }
    let dirty = app.request_frame(s.owner);
    if e.kind >= MOVE && e.kind <= UP { s.x = e.x; s.y = e.y; }
    if e.kind == WHEEL { let moved = tree.scroll_at(s.x, s.y, -e.y * 32); }
    let key = e.kind == KEY_DOWN;
    let event = kgpui::Input { s.x, s.y, e.kind == DOWN, e.kind == UP, key && e.key == gfx::scancode("Tab"),
          (e.mods & gfx::MOD_SHIFT) != 0, key && (e.key == gfx::scancode("Return") || e.key == gfx::scancode("Space")), e.kind == BLUR };
    let id = kgpui::dispatch(app.entries[s.owner.slot].value.input, tree.targets, event);
    if event.tab { tree.reveal(app.entries[s.owner.slot].value.input.focus); }
    id
}
extern fn input_area(id: u32, x: i32, y: i32, w: i32, h: i32, caret: i32) -> bool = "kg_input_area";
fn edit_event(s: Surface, editor: kgpui::Editor&, event: Event, text: const u8[:], multiline: bool = false) -> bool {
    if s.id == 0 || s.id != event.id { return false; }
    if event.obscures() || event.kind == BLUR || event.kind == CLOSE {
        editor.cancel_composition();
        return true;
    }
    if !multiline && (event.kind == TEXT || event.kind == COMPOSITION) {
        for byte in text { if byte == 10 || byte == 13 { return false; } }
    }
    if event.kind == COMPOSITION {
        if text.len == 0 { editor.cancel_composition(); return true; }
        // Editing events carry the scalar start and length in the two integer fields.
        return editor.compose_scalars(text, event.key, event.mods);
    }
    if event.kind == TEXT {
        if text.len == 0 { return false; }
        if editor.composing { return editor.commit_composition(text); }
        return editor.insert_text(text);
    }
    if event.kind != KEY_DOWN { return false; }
    if multiline && !editor.composing && event.key == gfx::scancode("Return") { return editor.insert_text("\n"); }
    return desktop::edit(editor, gfx::Event { kind: gfx::EVENT_KEY, scancode: event.key, mods: event.mods, down: true, .. }, !multiline);
}

// Keep one batch per surface. A completion is delivered exactly once, only
// to the live window generation that saw the start. File paths are data.
struct Payload { file: bool, start: i64, end: i64 }
root struct Drops {
    owner: kgpui::Entity<kgpui::Window>, active: bool, x: f32, y: f32,
    items: Payload[>..<], bytes: u8[>..<],
}
fn drop_event<G>(s: Surface, app: kgpui::App<G>&, batch: Drops&, e: Event, data: const u8[:]) -> bool {
    if s.id == 0 || e.id != s.id || !kgpui::valid(app.entries, s.owner) { return false; }
    if e.obscures() || !app.drawable_window(s.owner) || e.kind == CLOSE { batch.active = false; return false; }
    if e.kind == DROP_BEGIN {
        batch.owner = s.owner;
        batch.active = true;
        batch.items.clear();
        batch.bytes.clear();
        batch.x = e.x;
        batch.y = e.y;
        return false;
    }
    if !batch.active || batch.owner.slot != s.owner.slot || batch.owner.generation != s.owner.generation { return false; }
    if e.kind == DROP_POSITION || e.kind == DROP_TEXT || e.kind == DROP_FILE {
        batch.x = e.x;
        batch.y = e.y;
        if e.kind != DROP_POSITION {
            if data.len == 0 || !kgpui::valid_utf8(data) { batch.active = false; return false; }
            let start = batch.bytes.len;
            batch.bytes.append(data);
            batch.items.push(Payload { e.kind == DROP_FILE, start, batch.bytes.len });
        }
        return false;
    }
    if e.kind != DROP_COMPLETE { return false; }
    batch.active = false;
    batch.items.len > 0
}

// Keep the recognizer with the surface, never with a shared layout tree.
fn send_touch<G>(s: Surface, app: kgpui::App<G>&, tree: kgpui::Tree&, t: kgpui::Touches&, e: Event) -> kgpui::TouchChange {
    if s.id == 0 || s.id != e.id || !kgpui::valid(app.entries, s.owner) { return kgpui::TouchChange { .. }; }
    if e.obscures() || e.kind == BLUR || e.kind == CLOSE {
        t.clear_touches(app.entries[s.owner.slot].value.input);
    }
    if !app.drawable_window(s.owner) || e.kind < TOUCH_BEGIN || e.kind > TOUCH_CANCEL { return kgpui::TouchChange { .. }; }
    let phases = [kgpui::TouchPhase.Begin, kgpui::TouchPhase.Move, kgpui::TouchPhase.End, kgpui::TouchPhase.Cancel];
    let point = kgpui::Contact { e.device, e.finger, e.x, e.y };
    let result = t.touch(tree, app.entries[s.owner.slot].value.input, phases[e.kind - TOUCH_BEGIN], point);
    if result.accepted {
        if e.kind == TOUCH_BEGIN { let activated = app.activate_window(s.owner); }
        if result.dx != 0 || result.dy != 0 { let moved = tree.pan_at(t.origin_x, t.origin_y, -result.dx, -result.dy); }
        let dirty = app.request_frame(s.owner);
    }
    result
}

extern fn window_under(id: u32, x: f32&, y: f32&) -> u32 = "kg_window_under";
fn destination(e: Event) -> Event {
    var result = e;
    let id = window_under(e.id, result.x, result.y);
    result.id = id;
    result
}
