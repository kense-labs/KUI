import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.browser;
import kui from "./kui";
import os;
import std;
import base64;
import binary;

fn number(value: const u8[:]) -> i64 {
    let n, ok = parse_int(value);
    assert(ok);
    n
}
fn main() {
    let argv = args();
    assert(argv.len == 2 || argv.len == 3 || argv.len == 9 || argv.len == 10);
    var e = kgpui::Editor { .. };
    if argv.len == 3 || argv.len == 10 {
        let dir = argv[argv.len - 1];
        e.set_direction(if dir == "rtl" { kgpui::Direction.Rtl } else if dir == "ltr" { kgpui::Direction.Ltr } else { kgpui::Direction.Auto });
    }
    assert(e.load_text(argv[1]));
    if argv.len <= 3 {
        if argv.len == 3 { print(if e.row_rtl(0) { 1 } else { 0 }); }
        for unit in e.units { print(unit); }
        return;
    }
    let a = number(argv[2]);
    let b = number(argv[3]);
    let left = e.grapheme_offset(min(a, b), a == b);
    let right = e.grapheme_offset(max(a, b), true);
    assert(e.select_range(if a > b { right } else { left }, if a > b { left } else { right }));
    var f = kui::Field { kgpui::Rect { 24, 34, 312, 44 }, number(argv[5]) / 1000.0, number(argv[4]) != 0, false, false };
    var t = kgpui::TextLayout { .. };
    var data: u8[>..] = [];
    assert(base64::decode(data, argv[8]) && data.len == (e.units.len - 1) * 8);
    var edges: f32[>..<] = [];
    for i in data.len / 4 { edges.push(binary::u32le(data, i * 4) / 1000.0); }
    assert(t.shape_line(e, edges, 20));
    e.upstream = e.selection.cursor > 0;
    if number(argv[6]) >= 0 {
        let at = f.drop_index(e, t, number(argv[6]) / 1000.0, number(argv[7]) / 1000.0);
        print(if at < 0 { -1 } else { e.utf16_offset(at) });
        return;
    }
    var scene = kgpui::Scene { .. };
    let viewport = kgpui::Rect { 0, 0, 360, 112 };
    let theme = kui::theme(false);
    scene.draw(viewport, viewport, theme.surface, kgpui::Paint.Fill { 0 });
    assert(f.paint_field(e, t, scene, viewport, theme, true));
    print(e.selection.anchor, " ", e.selection.cursor, " ", f.offset, " ", e.boundaries.len - 1);
    let cursor = e.selection.cursor;
    print(e.utf16_offset(max(0, cursor - 1)), " ", e.utf16_offset(min(e.boundaries.len - 1, cursor + 1)));
    browser::present(scene);
}
