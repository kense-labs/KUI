import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import std;
import os;
import base64;

fn main() {
    dictionary_cases();
    var count = 0;
    var failed = 0;
    var flags: u8[>..<] = [];
    loop {
        var line: u8[>..] = [];
        if !read_line(line) { break; }
        var data: u8[>..] = [];
        var split = 0;
        while line[split] != 32 { split++; }
        assert(base64::decode(data, line[0..split]));
        kgpui::line_breaks(data, flags);
        count++;
        var index = split + 1;
        for i in flags.len {
            if i < data.len && (data[i] & 192) == 128 { assert(flags[i] == 0); continue; }
            if flags[i] + 48 != line[index] {
                if failed < 10 { print("Case ", count, " byte ", i); }
                failed++;
            }
            index++;
        }
        assert(index == line.len);
    }
    print(count, " Unicode 17 line break cases, ", failed, " failures");
    assert(count == 19338 && failed == 0);
}

fn dictionary_cases() {
    var e = kgpui::Editor { .. };
    var rows:  kgpui::TextLine[>..<] = [];
    var flags: u8[>..<]              = [];
    assert(e.load_text("ภาษาไทยภาษาไทย") && e.needs_dictionary());
    let original = e.revision;
    var edges: f32[>..<] = [];
    for i in e.units.len - 1 { edges.append([0, 10]); }
    assert(e.plan_rows(edges, 60, rows) && rows[0].end == 6);
    flags.resize(15, 0);
    for i in [4, 7, 11, 14] { flags[i] = 1; }
    assert(e.set_dictionary_breaks(flags) && e.revision == original + 1 && !e.needs_dictionary());
    assert(e.plan_rows(edges, 60, rows) && rows.len == 4 && rows[0].end == 4 && rows[1].end == 7 && rows[2].end == 11);
    assert(e.set_dictionary_breaks(flags) && e.revision == original + 1);
    assert(!e.set_dictionary_breaks(flags[0..14]));
    flags[5] = 2;
    assert(!e.set_dictionary_breaks(flags) && e.revision == original + 1);
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { .. });
    let item = tree.add(root, 2, kgpui::Style { .. });
    assert(tree.measure_paragraph(item, e, edges, 16));
    tree.layout(kgpui::Rect { 0, 0, 60, 160 });
    assert(tree.nodes[item].paragraph.minimum == 40 && tree.nodes[item].bounds.h == 64);
    assert(e.set_dictionary_breaks([]) && e.plan_rows(edges, 60, rows) && rows[0].end == 6);
    assert(e.replace_range(0, 1, "ภ") && e.needs_dictionary() && e.breaks.len == 0);
    assert(e.undo() && e.needs_dictionary());
    // Malicious all-ones input cannot split Latin words, a grapheme, or a joiner.
    assert(e.load_text("ab👩‍💻ก้ข‍คง"));
    flags.clear();
    flags.resize(e.units[e.units.len - 1] + 1, 1);
    assert(e.set_dictionary_breaks(flags) && e.breaks[1] == 0);
    assert(e.breaks[e.boundaries[4]] == 1 && e.breaks[e.boundaries[5]] == 0 && e.breaks[e.boundaries[6]] == 1);
    assert(e.breaks[e.boundaries[3] + 3] == 0);
    assert(e.load_text("Latin 中文 12") && !e.needs_dictionary());
    assert(e.load_text("") && e.set_dictionary_breaks([1]) && !e.needs_dictionary());
    print("Dictionary boundaries, fallback, invalidation and grapheme guards passed");
}
