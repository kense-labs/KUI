import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kui from "./kui";
import std;
fn main() {
    reflow();
    var edit = kgpui::Editor { .. };
    var t = kgpui::TextLayout { .. };
    var rows:  kgpui::TextLine[>..<] = [];
    var edges: f32[>..<]             = [];
    assert(edit.load_text("ab cd\r\n\nאב\n"));
    for i in edit.units.len - 1 { edges.append([0, 10]); }
    assert(edit.plan_rows(edges, 35, rows) && rows.len == 5);
    assert(rows[0].end == 3 && rows[1].start == 3 && rows[1].end == 5 && rows[2].start == 6 && rows[2].end == 6 && rows[3].start == 7);
    let shaped = [0 as f32, 10, 10, 20, 20, 30, 0, 10, 10, 20, 0, 0, 0, 0, 20, 10, 10, 0, 0, 0];
    assert(t.shape_rows(edit, rows, shaped, 20));
    assert(t.hit_text(1, 65).index == 9 && t.hit_text(19, 65).index == 7);
    assert(t.hit_text(0, 55).index == 6 && t.hit_text(0, 95).index == 10);
    assert(t.caret_rect(kgpui::Caret { 3, true }).x == 30 && t.caret_rect(kgpui::Caret { 3, true }).y == 0);
    assert(t.caret_rect(kgpui::Caret { 3, false }).x == 0 && t.caret_rect(kgpui::Caret { 3, false }).y == 20);
    assert(edit.select_range(2, 2));
    var a = kui::textarea(10, 10, 200);
    for i in [5, 6, 7, 10] { assert(t.move_row(edit, 1, false, a.preferred) && edit.selection.cursor == i); }
    assert(t.move_row(edit, -4, true, a.preferred) && edit.selection.cursor == 2 && edit.selection.anchor == 10);
    var scene = kgpui::Scene { .. };
    assert(a.paint_area(edit, t, scene, kgpui::Rect { 0, 0, 240, 400 }, kui::theme(false)));
    assert(scene.commands[2].rect.y == 20 && scene.commands[4].rect.y == 40);
    a.scroll_area(t, 100);
    assert(a.scroll == 10);
    assert(a.point_area(edit, t, kgpui::Input { x: 24, y: 75, down: true, up: true, .. }, 400));
    assert(edit.selection.cursor == 9 && a.focused);
    assert(a.point_area(edit, t, kgpui::Input { x: 205, y: 115, down: true, .. }, 400));
    assert(a.point_area(edit, t, kgpui::Input { x: 205, y: 515, up: true, .. }, 400));
    assert(!a.resizing && a.bounds.h == 300 && a.scroll == 0);
    assert(kui::resize_height(110, 1000, 1000) == 640 && kui::resize_height(210, -300, 400) == 110);
    a.disabled = true;
    assert(!a.point_area(edit, t, kgpui::Input { x: 195, y: 295, down: true, .. }, 400) && !a.focused);
    print("Textarea hard/soft breaks, visual caret, scroll, resize and selection passed");
}

fn reflow() {
    var e = kgpui::Editor { .. };
    var rows: kgpui::TextLine[>..<] = [];
    var text = kgpui::TextLayout { .. };
    assert(e.load_text("a bcde\r\n\n👩‍💻中"));
    let paragraph = [0 as f32, 5, 5, 10, 10, 15, 15, 20, 20, 25, 25, 30, 0, 0, 0, 0, 0, 12, 12, 22];
    assert(e.plan_rows(paragraph, 20, rows) && rows.len == 5);
    assert(rows[0].end == 2 && rows[1].end == 6);
    let shaped = [0 as f32, 5, 5, 10, 0, 5, 5, 11, 11, 18, 18, 21, 0, 0, 0, 0, 12, 0, 10, 0];
    assert(e.refine_rows(shaped[0..6], 20, rows) == -1 && rows.len == 5);
    assert(e.refine_rows(shaped, 0, rows) == 0);
    assert(e.refine_rows(shaped, 20, rows) == 1 && rows.len == 6);
    assert(rows[0].end == 2 && rows[1].end == 5 && rows[2].start == 5 && rows[2].end == 6);
    assert(rows[3].start == 7 && rows[3].end == 7 && rows[4].start == 8);
    let fixed = [0 as f32, 5, 5, 10, 0, 5, 5, 11, 11, 18, 0, 3, 0, 0, 0, 0, 12, 0, 10, 0];
    assert(e.refine_rows(fixed, 20, rows) == 0 && text.shape_rows(e, rows, fixed, 18, 20));
    assert(text.caret_rect(kgpui::Caret { 5, true }).y == 18 && text.caret_rect(kgpui::Caret { 5, false }).y == 36);
    assert(e.load_text("a b c"));
    assert(e.plan_rows([0, 5, 5, 10, 10, 15, 15, 20, 20, 25], 20, rows));
    let offset = [2 as f32, 7, 7, 12, 12, 17, 17, 22, 0, 5];
    assert(e.refine_rows(offset, 20, rows) == 1 && rows.len == 2 && rows[0].end == 2 && rows[1].end == 5);
    assert(e.load_text("👩‍💻") && e.plan_rows([0, 30], 10, rows));
    assert(e.refine_rows([30, 0], 10, rows) == 0 && rows.len == 1);
    print("Shaped row overflow, hard separators, repacking and caret affinity passed");
}
