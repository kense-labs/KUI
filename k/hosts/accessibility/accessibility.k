namespace accessibility;
import kgpui;
extern fn connect(title: const u8[:], detached: bool) -> u64 = "kg_ax_create";
extern fn disconnect(handle: u64) = "kg_ax_free";
extern fn add_button(handle: u64, key: i64, label: const u8[:], enabled: bool, checked: i64, x: f32, y: f32, w: f32, h: f32) = "kg_ax_add";
extern fn publish_tree(handle: u64) = "kg_ax_publish";
extern fn poll(handle: u64) -> i64 = "kg_ax_poll";
extern fn press(handle: u64, key: i64, label: const u8[:], checked: i64) -> bool = "kg_ax_press";

fn update(handle: u64, scene: kgpui::Scene&) {
    if handle == 0 { return; }
    for button in scene.buttons {
        let r = button.bounds;
        if r.w <= 0 || r.h <= 0 { continue; }
        add_button(handle, button.id, scene.bytes[button.start..button.start + button.length], button.enabled && !button.busy, button.checked, r.x, r.y, r.w, r.h);
    }
    publish_tree(handle);
}

extern fn add_field(handle: u64, key: i64, label: const u8[:], value: const u8[:], revision: i64, start: i64, end: i64, focused: bool, x: f32, y: f32, w: f32, h: f32) = "kg_ax_field";
extern fn edits(handle: u64, key: i64, revision: i64) -> i64 = "kg_ax_edits";
extern fn take(handle: u64, key: i64, revision: i64, destination: u8[:], start: i64&, end: i64&) -> bool = "kg_ax_take";
extern fn set_value(handle: u64, key: i64, value: const u8[:], start: i64, end: i64) -> bool = "kg_ax_set";
fn field(handle: u64, key: i64, label: const u8[:], e: kgpui::Editor&, focused: bool, r: kgpui::Rect) {
    if handle == 0 || r.w <= 0 || r.h <= 0 { return; }
    let a = e.utf16_offset(e.selection.anchor);
    let b = e.utf16_offset(e.selection.cursor);
    add_field(handle, key, label, e.text, e.revision, min(a, b), max(a, b), focused, r.x, r.y, r.w, r.h);
}
fn receive(handle: u64, key: i64, e: kgpui::Editor&) -> bool {
    let n = edits(handle, key, e.revision);
    if n < 0 || e.composing { return false; }
    var bytes: u8[>..<] = [];
    bytes.resize(n, 0);
    var start = 0;
    var end = 0;
    if !take(handle, key, e.revision, bytes, start, end) { return false; }
    if bytes != e.text && !e.replace_range(0, e.units.len - 1, bytes) { return false; }
    let a = e.grapheme_offset(start, false);
    let b = if end == start { a } else { e.grapheme_offset(end, true) };
    e.select_range(a, b)
}
