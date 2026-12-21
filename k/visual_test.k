import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import std;

fn main() {
    contextual_rows();
    var e = kgpui::Editor { .. };
    var t = kgpui::TextLayout { .. };
    assert(e.load_text("AאבB"));
    let edges = [0 as f32, 10, 30, 20, 20, 10, 30, 40];
    assert(t.shape_line(e, edges, 20));
    assert(!t.shape_line(e, edges[..6], 20) && !t.shape_line(e, edges, 0));
    assert(t.caret_rect(kgpui::Caret { 1, false }).x == 30);
    assert(t.caret_rect(kgpui::Caret { 1, true }).x == 10);
    assert(t.caret_rect(kgpui::Caret { 3, false }).x == 30);
    assert(t.caret_rect(kgpui::Caret { 3, true }).x == 10);
    for i in 40 {
        let hit = t.hit_text(i, 10);
        let expected = [0, 1, 3, 2, 2, 1, 3, 4];
        assert(hit.index == expected[i / 5]);
        assert(t.caret_rect(hit).x == (i + 5) / 10 * 10);
    }
    assert(e.select_range(0, 0));
    for x in [10, 20, 30, 40] {
        assert(t.visual_move(e, true, false));
        assert(t.caret_rect(kgpui::Caret { e.selection.cursor, e.upstream }).x == x);
    }
    for x in [30, 20, 10, 0] {
        assert(t.visual_move(e, false, false));
        assert(t.caret_rect(kgpui::Caret { e.selection.cursor, e.upstream }).x == x);
    }
    assert(t.visual_move(e, true, true) && e.selection.anchor == 0 && e.selection.cursor == 1);
    assert(t.visual_move(e, true, true) && e.selection.anchor == 0 && e.selection.cursor == 2);
    var scene = kgpui::Scene { .. };
    assert(t.paint_text(e, scene, kgpui::Point { 3, 5 }, kgpui::Rect { 0, 0, 100, 30 }, kgpui::gray(0), kgpui::gray(100), true));
    assert(scene.commands.len == 3 && scene.commands[0].rect.x == 3 && scene.commands[1].rect.x == 23);
    assert(scene.commands[0].rect.w == 10 && scene.commands[1].rect.w == 10);
    assert(e.insert_text("👩‍💻") && !t.visual_move(e, true, false));
    let plain = t.typeset(e, 0, 20) { cluster => 10.0 };
    assert(plain && t.visual.len == 3 && t.visual[1].rtl);
    assert(t.hit_text(11, 0).index == 2 && t.hit_text(19, 0).index == 1);
    assert(e.load_text("abc"));
    let reset = t.typeset(e, 0, 20) { cluster => 10.0 };
    assert(reset && t.visual.len == 0 && t.hit_text(15, 0).index == 2);
    measured_rows();
    print("Bidi dual carets, visual arrows, split selection and invalidation passed");
}

fn measured_rows() {
    var e = kgpui::Editor { .. };
    e.set_direction(kgpui::Direction.Auto);
    var t = kgpui::TextLayout { .. };
    assert(e.load_text("אבגדה\nAאבB"));
    let ok = t.typeset(e, 30, 20) { cluster => 10.0 };
    assert(ok && t.lines.len == 4);
    assert(t.rtl[0] && t.rtl[1] && !t.rtl[2]);
    assert(t.hit_text(29, 0).index == 0 && t.hit_text(1, 0).index == 3);
    assert(t.hit_text(29, 21).index == 3 && t.hit_text(11, 21).index == 5);
    assert(t.caret_rect(kgpui::Caret { 3, true }).x == 0);
    assert(t.caret_rect(kgpui::Caret { 3, false }).x == 30);
    assert(e.select_caret(t.hit_text(1, 0), false) && t.visual_move(e, false, false));
    assert(e.selection.cursor == 3 && !e.upstream);
    assert(e.select_range(0, 1));
    var scene = kgpui::Scene { .. };
    assert(t.paint_text(e, scene, kgpui::Point { .. }, kgpui::Rect { 0, 0, 30, 20 }, kgpui::gray(0), kgpui::gray(80), false));
    assert(scene.commands[0].rect.x == 20 && scene.commands[0].rect.w == 10);
    assert(scene.bytes == "גבא");
    assert(e.load_text("א(ב)"));
    let brackets = t.typeset(e, 50, 20) { cluster => 10.0 };
    assert(brackets && t.measured_cells);
    scene.reset();
    assert(t.paint_text(e, scene, kgpui::Point { .. }, kgpui::Rect { 0, 0, 50, 20 }, kgpui::gray(0), kgpui::gray(80), false));
    assert(scene.bytes == "(ב)א" && scene.commands.len == 4);
    for i in 4 { assert(scene.commands[i].rect.x == 10 + i * 10); }
    var mirror: u8[>..<] = [];
    assert(kgpui::mirrored_cluster("«", mirror) && mirror == "»");
    assert(kgpui::mirrored_cluster("〈́", mirror) && mirror == "〉́");
    assert(t.shape_line(e, [40 as f32, 30, 30, 20, 20, 10, 10, 0], 20) && !t.measured_cells);
    // RLO spans a soft break. Neither formatting control consumes width.
    let override = [0xe2 as u8, 0x80, 0xae, 65, 66, 67, 68, 0xe2, 0x80, 0xac];
    assert(e.load_text(override));
    let forced = t.typeset(e, 20, 20) { cluster => 10.0 };
    assert(forced && t.lines.len == 2 && t.width == 20);

    assert(t.hit_text(1, 0).index == 3 && t.hit_text(1, 21).index == 5);
    assert(t.hit_text(19, 0).index == 1 && t.hit_text(19, 21).index == 3);
}

// Independent unit-width host. Compare crossing a wrap with resolving
// the entire paragraph once, including neutral context without controls.
fn contextual_rows() {
    var e = kgpui::Editor { .. };
    var runs:     kgpui::HostRun[>..<] = [];
    var edges:    f32[>..<]            = [];
    var expected: f32[>..<]            = [];
    let override = [0xe2 as u8, 0x80, 0xae];
    let pop = [0xe2 as u8, 0x80, 0xac];
    let isolate = [0xe2 as u8, 0x81, 0xa8];
    let pdi = [0xe2 as u8, 0x81, 0xa9];
    var cases = 0;
    for direction in [kgpui::Direction.Ltr, kgpui::Direction.Rtl, kgpui::Direction.Auto] {
        e.set_direction(direction);
        for source in ["Aא-ב2 4C", "א(12+3)ב", "Aب1,2A", "abc-23(de)!", str(override, "A12ב", pop, "cd"), str("1", isolate, "-א ", override, "ab", pop, "3", pdi, "B")] {
            assert(e.load_text(source));
            let n = e.boundaries.len - 1;
            for split in 1..n {
                let rows = [kgpui::TextLine { 0, split, 0 }, kgpui::TextLine { split, n, 0 }];
                e.host_runs(rows, runs);
                if runs.len == 0 { continue; }
                expected.clear();
                edges.clear();
                for i in n {
                    let cp, size = kgpui::utf8_decode(e.text, e.boundaries[i]);
                    let hidden = cp >= 0x202a && cp <= 0x202e || cp >= 0x2066 && cp <= 0x2069;
                    expected.append([0, if hidden { 0.0 } else { 1.0 }]);
                    edges.append([0, 0]);
                }
                e.reorder_edges(rows, expected);
                for run in runs {
                    for i in run.start..run.end {
                        let x = if run.rtl { run.end - i - 1 } else { i - run.start };
                        edges[2 * i] = x;
                        edges[2 * i + 1] = x + 1;
                    }
                }
                e.place_runs(rows, runs, edges);
                for run in runs {
                    for i in 2 * run.start..2 * run.end { assert(expected[i] == edges[i]); }
                }
                cases++;
            }
        }
    }
    assert(cases == 69);
    print(cases, " contextual row splits passed");
}
