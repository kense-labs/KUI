namespace kui;
import kgpui;
import theme;
import std;
import math;

struct Textarea {
    bounds:  kgpui::Rect, scroll: f32, preferred: f32 = -1,
    focused: bool, disabled: bool, invalid: bool, dragging: bool, resizing: bool,
    start_y: f32, start_height: f32,
}
fn textarea(x: f32, y: f32, width: f32) -> Textarea {
    Textarea { bounds: kgpui::Rect { x, y, width, 110 }, .. }
}
fn text_box(a: Textarea) -> kgpui::Rect {
    let r = a.bounds;
    kgpui::Rect { r.x + 12, r.y + 10, max(0.0, r.w - 24), max(0.0, r.h - 20) }
}
fn grip(a: Textarea) -> kgpui::Rect {
    let r = a.bounds;
    kgpui::Rect { r.x + r.w - 20, r.y + r.h - 20, 20, 20 }
}
fn resize_height(start: f32, delta: f32, viewport: f32) -> f32 {
    clamp(start + delta, 110.0, clamp(viewport - 100, 110.0, 640.0))
}
fn scroll_area(a: Textarea&, t: kgpui::TextLayout&, dy: f32) {
    a.scroll = clamp(a.scroll + dy, 0.0, max(0.0, t.lines.len * t.height - a.text_box().h));
}
fn reveal_area(a: Textarea&, e: kgpui::Editor&, t: kgpui::TextLayout&) {
    let caret = t.caret_rect(kgpui::Caret { e.selection.cursor, e.upstream });
    let h = a.text_box().h;
    a.scroll = clamp(a.scroll, max(0.0, caret.y + caret.h - h), caret.y);
    a.scroll_area(t, 0);
}
fn point_area(a: Textarea&, e: kgpui::Editor&, t: kgpui::TextLayout&, input: kgpui::Input, viewport: f32) -> bool {
    if input.cancel || a.disabled {
        a.resizing = false;
        a.dragging = false;
        a.focused = false;
        e.cancel_composition();
        return false;
    }
    if input.down {
        a.resizing = kgpui::inside(a.grip(), input.x, input.y);
        a.dragging = false;
        if a.resizing { a.start_y = input.y; a.start_height = a.bounds.h; }
        else { a.focused = kgpui::inside(a.bounds, input.x, input.y); a.dragging = a.focused; }
    }
    if a.resizing {
        a.bounds.h = resize_height(a.start_height, input.y - a.start_y, viewport);
        a.scroll_area(t, 0);
        if input.up { a.resizing = false; }
        return true;
    }
    if !a.dragging { return false; }
    if input.up { a.dragging = false; }
    if t.revision != e.revision || e.composing { return false; }
    let b = a.text_box();
    let hit = t.hit_text(input.x - b.x, input.y - b.y + a.scroll);
    a.preferred = -1;
    if !e.select_caret(hit, !input.down || input.reverse) { return false; }
    a.reveal_area(e, t);
    true
}
fn paint_area(a: Textarea&, e: kgpui::Editor&, t: kgpui::TextLayout&, scene: kgpui::Scene&, mask: kgpui::Rect, theme: Theme) -> bool {
    if e.revision != t.revision || t.lines.len == 0 { return false; }
    let r = a.bounds;
    let b = a.text_box();
    let focused = a.focused && !a.disabled;
    let border = if a.invalid { theme.danger } else if focused { theme.foreground } else { theme.border };
    scene.draw(mask, r, theme.surface, kgpui::Paint.Fill { 8 });
    scene.draw(mask, r, border, kgpui::Paint.Stroke { 8, 1 });
    a.scroll_area(t, 0);
    if !t.paint_text(e, scene, kgpui::Point { b.x, b.y - a.scroll }, kgpui::intersection(mask, b),
        if a.disabled { theme.secondary } else { theme.foreground }, theme.border, focused, e.upstream) { return false; }
    if !a.disabled {
        for reach in [7.0 as f32, 3.5] {
            let corner = kgpui::Rect { r.x + r.w - 4.5 - reach, r.y + r.h - 4.5, reach, -reach };
            scene.draw(mask, corner, if a.resizing { theme.secondary } else { theme.border }, kgpui::Paint.Line { 1 });
        }
    }
    true
}
