namespace kui;
import kgpui;
import theme;
import std;

struct Field { bounds: kgpui::Rect, offset: f32, focused: bool, dragging: bool, invalid: bool }
fn content_box(f: Field) -> kgpui::Rect {
    let r = f.bounds;
    kgpui::Rect { r.x + 12, r.y + (r.h - 20) / 2, max(0.0, r.w - 24), 20 }
}
fn locate(f: Field&, e: kgpui::Editor&, layout: kgpui::TextLayout&, event: kgpui::Input) -> bool {
    if event.cancel {
        f.focused = false;
        f.dragging = false;
        e.cancel_composition();
        return false;
    }
    if event.down {
        f.focused = kgpui::inside(f.bounds, event.x, event.y);
        f.dragging = f.focused;
    }
    if !f.dragging { return false; }
    if event.up { f.dragging = false; }
    let box = f.content_box();
    let hit = layout.hit_text(event.x - box.x + f.offset, 0);
    e.select_caret(hit, !event.down || event.reverse)
}
fn reveal_text(f: Field&, e: kgpui::Editor&, layout: kgpui::TextLayout&) {
    let width = max(0.0, f.content_box().w - 1);
    // A short RTL line has its physical origin to the right of the box start.
    if layout.rtl.len == 1 && layout.rtl[0] && layout.width < width { f.offset = layout.width - width; return; }
    let x = layout.caret_rect(kgpui::Caret { e.selection.cursor, e.upstream }).x;
    f.offset = clamp(f.offset, max(0.0, x - width), min(x, max(0.0, layout.width - width)));
}
fn paint_field(f: Field&, e: kgpui::Editor&, layout: kgpui::TextLayout&, scene: kgpui::Scene&, mask: kgpui::Rect, theme: Theme, caret: bool) -> bool {
    if e.revision != layout.revision || layout.lines.len != 1 { return false; }
    let r = f.bounds;
    let border = if f.invalid { theme.danger } else if f.focused { theme.foreground } else { theme.border };
    scene.draw(mask, r, theme.surface, kgpui::Paint.Fill { 8 });
    scene.draw(mask, r, border, kgpui::Paint.Stroke { 8, if f.focused { 2.0 } else { 1.0 } });
    let box = f.content_box();
    f.reveal_text(e, layout);
    layout.paint_text(e, scene, kgpui::Point { box.x - f.offset, box.y }, kgpui::intersection(box, mask), theme.foreground, theme.border, f.focused && caret, e.upstream)
}

// Return a grapheme boundary for a single-line drop. Do not disturb the
// existing selection or pending IME composition while probing a target.
fn drop_index(f: Field, e: kgpui::Editor&, layout: kgpui::TextLayout&, x: f32, y: f32) -> i64 {
    if e.composing || layout.revision != e.revision || layout.lines.len != 1 || !kgpui::inside(f.bounds, x, y) { return -1; }
    let box = f.content_box();
    layout.hit_text(x - box.x + f.offset, 0).index
}
fn drop_text(f: Field&, e: kgpui::Editor&, layout: kgpui::TextLayout&, x: f32, y: f32, text: const u8[:]) -> bool {
    let at = f.drop_index(e, layout, x, y);
    if at < 0 { return false; }
    for byte in text { if byte == 0 || byte == 10 || byte == 13 { return false; } }
    if !e.replace_range(at, at, text) { return false; }
    f.focused = true;
    f.dragging = false;
    true
}
