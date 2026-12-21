import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import std;
import os;
import base64;
fn main() {
    directions(); navigation();
    var e = kgpui::Editor { .. };
    e.set_direction(kgpui::Direction.Auto);
    var count = 0;
    loop {
        var line: u8[>..] = [];
        if !read_line(line) { break; }
        var bytes: u8[>..] = [];
        assert(base64::decode(bytes, line[2..]) && e.load_text(bytes));
        assert(e.row_rtl(0) == (line[0] == 49));
        count++;
    }
    assert(count == 28);
    print(count, " Unicode automatic paragraph levels passed");
}

fn directions() {
    var e = kgpui::Editor { .. };
    e.set_direction(kgpui::Direction.Auto);
    // The first strong inside a nested isolate does not determine the base.
    let nested = [0xe2 as u8, 0x81, 0xa8, 65, 0xe2, 0x81, 0xa6, 66, 0xe2, 0x81, 0xa9, 0xe2, 0x81, 0xa9, 0xd7, 0x90];
    assert(e.load_text(nested) && e.row_rtl(0));
    assert(e.load_text(nested[0..8]) && !e.row_rtl(0));
    let separate = [0xd7 as u8, 0x90, 0xe2, 0x80, 0xa8, 65, 13, 10, 66, 10, 0xd7, 0x91, 10];
    assert(e.load_text(separate));
    assert(e.row_rtl(0) && e.row_rtl(2) && !e.row_rtl(4) && e.row_rtl(6) && !e.row_rtl(8));
    assert(e.load_text("123 אב") && e.row_rtl(0));
    assert(e.replace_range(0, 0, "A") && !e.row_rtl(0));
    assert(e.undo() && e.row_rtl(0));
    assert(e.redo() && !e.row_rtl(0));
    e.set_direction(kgpui::Direction.Rtl);
    assert(e.row_rtl(0) && e.row_rtl(2));
    e.set_direction(kgpui::Direction.Ltr);
    assert(!e.row_rtl(0));
    print("Isolate depth, line separators, CRLF, forced direction and edits passed");
}

fn navigation() {
    var e = kgpui::Editor { .. };
    e.set_direction(kgpui::Direction.Auto);
    var t = kgpui::TextLayout { .. };
    assert(e.load_text("אבגד\nabc"));
    let edges = [20 as f32, 10, 10, 0, 20, 10, 10, 0, 0, 0, 0, 10, 10, 20, 20, 30];
    let rows = [kgpui::TextLine { 0, 2, 0 }, kgpui::TextLine { 2, 4, 0 }, kgpui::TextLine { 5, 8, 0 }];
    assert(t.shape_rows(e, rows, edges, 20, 40));
    assert(t.rtl[0] && t.rtl[1] && !t.rtl[2]);
    assert(t.hit_text(39, 1).index == 0 && t.hit_text(19, 1).index == 2);
    assert(t.caret_rect(kgpui::Caret { 2, true }).x == 20 && t.caret_rect(kgpui::Caret { 2, false }).x == 40);
    assert(e.select_range(0, 0));
    for i in 2 { assert(t.visual_move(e, false, false)); }
    assert(e.selection.cursor == 2 && e.upstream);
    assert(t.visual_move(e, false, false) && e.selection.cursor == 2 && !e.upstream);
    assert(t.visual_move(e, true, false) && e.selection.cursor == 2 && e.upstream);
    assert(t.visual_move(e, false, true) && t.visual_move(e, false, true) && e.selection.anchor == 2 && e.selection.cursor == 3);
    assert(e.select_range(4, 4) && t.visual_move(e, false, false) && e.selection.cursor == 5);
    assert(t.visual_move(e, false, false) && e.selection.cursor == 4);
    var scene = kgpui::Scene { .. };
    let view = kgpui::Rect { 0, 0, 40, 60 };
    assert(e.select_range(0, 1));
    assert(t.paint_text(e, scene, kgpui::Point { 0, 0 }, view, kgpui::gray(0), kgpui::gray(128), true));
    assert(scene.commands[0].rect.x == 30 && scene.commands[0].rect.w == 10);
    assert(scene.commands[1].rect.x == 20 && scene.commands[3].rect.x == 0);
    match scene.commands[1].paint { Text p => { assert(p.rtl); }, _ => { assert(false); }, }
    e.set_direction(kgpui::Direction.Ltr);
    assert(!t.visual_move(e, true, false));
    e.set_direction(kgpui::Direction.Rtl);
    assert(e.load_text("") && t.shape_rows(e, [kgpui::TextLine { 0, 0, 0 }], [], 20, 40));
    assert(t.caret_rect(kgpui::Caret { 0, false }).x == 40);
    print("RTL row origins, hit tests, wrap affinity, arrows and selection passed");
}
