import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.browser;
import kui from "./kui";
import base64;
import binary;
import std;
import os;

fn numeric(text: const u8[:]) -> i64 {
    let v, ok = parse_int(text);
    assert(ok);
    v
}
fn metric(text: const u8[:]) -> f32 { numeric(text) / 1000.0 }
fn unpack_edges(text: const u8[:], edges: f32[>..<]&) {
    var data: u8[>..] = [];
    assert(base64::decode(data, text) && data.len % 8 == 0);
    edges.clear();
    for i in data.len / 4 { edges.push(binary::u32le(data, i * 4) / 1000.0); }
}
// Rows are emitted by this module. Reuse the final plan for navigation and
// painting so that offsets and measurements always refer to the same lines.
fn unpack_rows(data: const u8[:], rows: kgpui::TextLine[>..<]&) {
    var at = 0;
    var start = -1;
    for i in data.len {
        if data[i] == 32 { start = numeric(data[at + 1..i]); at = i + 1; }
        if data[i] == 10 {
            rows.push(kgpui::TextLine { start, numeric(data[at..i]), 0 });
            at = i + 1;
            start = -1;
        }
    }
    assert(at == data.len);
}
fn main() {
    let argv = args();
    assert(argv.len == 16);
    var e = kgpui::Editor { .. };
    e.set_direction(if argv[15] == "rtl" { kgpui::Direction.Rtl } else if argv[15] == "ltr" { kgpui::Direction.Ltr } else { kgpui::Direction.Auto });
    assert(e.load_text(argv[1]));
    var a = kui::textarea(24, 56, 352);
    var rows:  kgpui::TextLine[>..<] = [];
    var edges: f32[>..<]             = [];
    var runs:  kgpui::HostRun[>..<]  = [];
    if argv[2].len == 0 {
        if e.needs_dictionary() {
            print("dictionary");
            flush_stdout();
            var reply: u8[>..] = [];
            var flags: u8[>..] = [];
            assert(read_line(reply) && base64::decode(flags, reply));
            assert(e.set_dictionary_breaks(flags));
        }
        for n in e.units { print(n); }
        print("-");
        assert(e.plan_rows(edges, 0, rows));
        var initial = true;
        loop {
            e.host_runs(rows, runs);
            var at = 0;
            for r in rows.len {
                let row = rows[r];
                while at < runs.len && runs[at].row < r { at++; }
                let split = at < runs.len && runs[at].row == r;
                print(if split { "s" } else if e.row_rtl(row.start) { "r" } else { "l" }, row.start, " ", row.end);
            }
            for run in runs { print(if run.rtl { "R" } else { "L" }, run.start, " ", run.end); }
            flush_stdout();
            var reply: u8[>..] = [];
            assert(read_line(reply));
            unpack_edges(reply, edges);
            assert(edges.len == 2 * (e.units.len - 1));
            e.place_runs(rows, runs, edges);
            if initial {
                let hard = rows.len;
                assert(e.plan_rows(edges, a.text_box().w, rows));
                initial = false;
                if rows.len != hard { continue; }
            }
            let change = e.refine_rows(edges, a.text_box().w, rows);
            assert(change >= 0);
            if change == 0 { break; }
        }
    } else {
        unpack_rows(argv[2], rows);
        unpack_edges(argv[3], edges);
        assert(e.valid_rows(rows, edges));
        e.host_runs(rows, runs);
        e.place_runs(rows, runs, edges);
    }
    var t = kgpui::TextLayout { .. };
    assert(t.shape_rows(e, rows, edges, 20, a.text_box().w));
    t.runs.append(runs);
    let anchor = numeric(argv[4]);
    let cursor = numeric(argv[5]);
    let start = e.grapheme_offset(min(anchor, cursor), anchor == cursor);
    let end = e.grapheme_offset(max(anchor, cursor), true);
    assert(e.select_range(if anchor > cursor { end } else { start }, if anchor > cursor { start } else { end }));
    e.upstream = numeric(argv[6]) == 1;
    a.focused = numeric(argv[7]) == 1;
    a.scroll = metric(argv[8]);
    a.bounds.h = kui::resize_height(0, metric(argv[9]), 360);
    a.preferred = metric(argv[10]);
    let action = argv[11];
    let x = metric(argv[12]);
    let y = metric(argv[13]);
    let extend = numeric(argv[14]) == 1;
    if action == "ArrowUp" || action == "ArrowDown" {
        let moved = t.move_row(e, if action == "ArrowUp" { -1 } else { 1 }, extend, a.preferred);
    } else if action == "ArrowLeft" || action == "ArrowRight" {
        a.preferred = -1;
        let moved = t.visual_move(e, action == "ArrowRight", extend);
    } else if action == "point" || action == "drag" {
        // Pointer capture belongs to the host across WASM invocations.
        a.dragging = action == "drag";
        let hit = a.point_area(e, t, kgpui::Input { x: x, y: y, down: !a.dragging, up: true, reverse: extend, .. }, 360);
    } else if action == "resize" {
        a.bounds.h = kui::resize_height(x, y, 360);
        a.resizing = true;
    } else if action == "scroll" { a.scroll_area(t, y); }
    if action != "paint" && action != "scroll" && action != "resize" { a.reveal_area(e, t); }
    var scene = kgpui::Scene { .. };
    let viewport = kgpui::Rect { 0, 0, 400, 360 };
    let theme = kui::theme(false);
    scene.draw(viewport, viewport, theme.surface, kgpui::Paint.Fill { 0 });
    scene.label(viewport, kgpui::Rect { 24, 26, 84, 20 }, theme.foreground, "Project note");
    assert(a.paint_area(e, t, scene, viewport, theme));
    let s = e.selection;
    let r = t.caret_rect(kgpui::Caret { s.cursor, e.upstream });
    print(e.utf16_offset(s.anchor), " ", e.utf16_offset(s.cursor), " ", if e.upstream { 1 } else { 0 }, " ", a.scroll, " ", a.bounds.h, " ", a.preferred, " ", t.lines.len, " ", r.x, " ", r.y);
    print(e.utf16_offset(max(0, s.cursor - 1)), " ", e.utf16_offset(min(e.units.len - 1, s.cursor + 1)));
    browser::present(scene);
}
