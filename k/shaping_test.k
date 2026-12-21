import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import shaping from "./hosts/shaping";
import ui;
import os;
import std;

fn main() {
    let trace = args().len > 1;
    var line = shaping::Line { font: shaping::make_font(embed_file("../apps/story/assets/LatinMedium.ttf"), 14), .. };
    defer line.dispose();
    assert(line.font != 0);
    var layout = kgpui::TextLayout { .. };
    var e = kgpui::Editor { .. };
    var scene = kgpui::Scene { .. };
    let ctx = ui::Context { .. };
    let mask = kgpui::Rect { 0, 0, 360, 30 };
    var last: u8[>..<] = [];
    for sample in ["中", "文", "👩‍💻", "abc אבג 12 B", "שלום", "سلام", "مَرْحَبًا", "aאb", "שבת 123", "é", "office", "中文 123", "A👩‍💻é", "abc مرحبا!"] {
        assert(e.load_text(sample));
        assert(line.measure(ctx, layout, e, 20));
        let handle = line.handle;
        assert(layout.width > 0 && layout.visual.len == e.units.len - 1);
        for i in 2 {
            scene.reset();
            assert(layout.paint_text(e, scene, kgpui::Point { 5, 0 }, mask, kgpui::gray(0), kgpui::gray(155), false));
            let previous = line.version;
            assert(line.draw_labels(scene, 42));
            assert(line.version == previous + (if i == 0 { 1 } else { 0 }));
            assert(line.measure(ctx, layout, e, 20) && line.handle == handle);
            assert(scene.commands.len == 1);
            match scene.commands[0].paint { Image im => { assert(im.key == 42 && im.version == line.version); }, _ => { assert(false); }, }
        }
        var ink = 0;
        var colored = 0;
        for i in line.width * line.height {
            if line.pixels[4 * i + 3] > 32 {
                ink++;
                if line.pixels[4 * i] != line.pixels[4 * i + 2] { colored++; }
            }
        }
        assert(ink > 4);
        if sample == "中" { last.append(line.pixels); }
        if sample == "文" { assert(last != line.pixels); }
        if sample == "👩‍💻" { assert(colored > 10 && layout.visual.len == 1); }
        var row: u8[>..<] = [];
        for c in layout.visual {
            row.append(str(" ", if c.rtl { -1 - c.index } else { c.index }));
            let span = c.right - c.left;
            if span < 0.01 { continue; }
            let a = layout.hit_text(c.left + span * 0.2, 0);
            let b = layout.hit_text(c.right - span * 0.2, 0);
            assert(a.index == c.index + (if c.rtl { 1 } else { 0 }) && b.index == c.index + (if c.rtl { 0 } else { 1 }));
            assert(layout.caret_rect(a).x == c.left && layout.caret_rect(b).x == c.right);
        }
        if trace { print(sample, "|", row); }
    }
    for cluster in ["é", "👩‍💻", "中"] {
        let expected = str(cluster, "…");
        assert(e.load_text(expected) && line.measure(ctx, layout, e, 20));
        let width = layout.width + 0.1;
        assert(e.load_text(str(cluster, "MMMMMMMM")) && line.measure(ctx, layout, e, 20));
        assert(line.fit_label(ctx, layout, e, 20, width) && line.text == expected && layout.width <= width);
    }
    labels();
    baseline_ink();
    paragraph_grid();
    dictionary_layout();
    rtl_shaping(trace);
    if !trace { print("Native shaping, fallback, cache and directional carets passed"); }
}

fn labels() {
    var cache = shaping::Labels { font: shaping::make_font(embed_file("../apps/story/assets/LatinMedium.ttf"), 14), .. };
    defer cache.dispose_labels();
    var scene = kgpui::Scene { .. };
    let ctx = ui::Context { .. };
    for frame in 5 {
        scene.reset();
        let mask = kgpui::Rect { frame * 2, 0, 310, 60 };
        scene.label(mask, mask, kgpui::gray(0), "中文");
        scene.label(mask, mask, kgpui::gray(if frame < 3 { 0 } else { 255 }), if frame < 2 { "שלום" } else { "سلام" });
        let previous = cache.serial;
        assert(cache.prepare_labels(ctx, scene, 10));
        assert(cache.records.len == 2 && scene.commands.len == 2);
        assert(cache.records[0].version == 1);
        assert(cache.serial == previous + (if frame == 0 { 2 } else if frame == 1 || frame == 4 { 0 } else { 1 }));
        for i in 2 {
            match scene.commands[i].paint {
                Image im => { assert(im.key == 10 + i && im.version == cache.records[i].version); },
                _ => { assert(false); },
            }
        }
    }
    let box = kgpui::Rect { 0, 0, 110, 65 };
    for em in [12, 30, 30, 12] {
        let previous = cache.serial;
        let same = cache.records[0].size == em;
        scene.reset();
        scene.label(box, box, kgpui::gray(0), "0", em);
        assert(cache.prepare_labels(ctx, scene, 10));
        assert(cache.records[0].size == em && cache.records[0].h == (if em == 30 { 42 } else { 17 }));
        assert(cache.serial == previous + (if same { 0 } else { 1 }));
    }
    for frame in 4 {
        scene.reset();
        let r = kgpui::Rect { 0, 0, 46, 30 };
        let text = "A👩‍💻é very long label";
        let shortened = frame == 1 || frame == 2;
        let serial = cache.serial;
        scene.label(r, r, kgpui::gray(0), text, 14, true, shortened);
        assert(cache.prepare_labels(ctx, scene, 10));
        assert(cache.records.len == 1 && cache.records[0].ellipsis == shortened);
        assert(cache.serial == serial + (if frame == 2 { 0 } else { 1 }));
        assert(cache.data[..text.len] == text);
    }
    for pass in 3 {
        scene.reset();
        let previous = cache.serial;
        scene.label(box, box, kgpui::gray(0), "A", 14, false, false, false, 0, pass != 0);
        scene.commands[0].opacity = if pass == 2 { 0.25 } else { 0.5 };
        assert(cache.prepare_labels(ctx, scene, 10));
        assert(scene.commands[0].opacity == (if pass == 2 { 0.25 } else { 0.5 }));
        assert(cache.serial == previous + (if pass == 2 { 0 } else { 1 }));
        if pass != 0 { assert(scene.commands[0].rect.x > box.w * 0.75); }
    }
    scene.reset();
    assert(cache.prepare_labels(ctx, scene, 10) && cache.records.len == 0 && cache.data.len == 0);
}

fn ink_bottom(line: shaping::Line&, r: kgpui::Rect) -> i64 {
    var scene = kgpui::Scene { .. };
    scene.label(kgpui::Rect { 0, 0, 200, 80 }, r, kgpui::gray(0), "H");
    assert(line.draw_line(scene, 0, 88));
    var bottom = -1;
    for i in line.width * line.height {
        if line.pixels[i * 4 + 3] > 120 { bottom = i / line.width; }
    }
    assert(bottom >= 0);
    (r.y as i64) + bottom
}
fn baseline_ink() {
    let font = embed_file("../apps/story/assets/LatinMedium.ttf");
    var small = shaping::Line { font: shaping::make_font(font, 14), .. };
    var large = shaping::Line { font: shaping::make_font(font, 28), .. };
    defer small.dispose();
    defer large.dispose();
    var edit = kgpui::Editor { .. };
    assert(edit.load_text("H"));
    var layout = kgpui::TextLayout { .. };
    let ctx = ui::Context { .. };
    assert(small.measure(ctx, layout, edit, 20));
    assert(large.measure(ctx, layout, edit, 40));
    let a = small.baseline(20);
    let b = large.baseline(40);
    assert(a > 0 && b > a);
    var t = kgpui::Tree { .. };
    let row = t.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Row, align: kgpui::Align.Baseline, .. });
    let one = t.add(row, 2, kgpui::Style { baseline: a, basis: 40, cross: 20, .. });
    let group = t.add(row, 3, kgpui::Style { flow: kgpui::Flow.Row, align: kgpui::Align.Baseline, inset_y: 2, .. });
    let two = t.add(group, 4, kgpui::Style { baseline: b, basis: 60, cross: 40, .. });
    t.layout(kgpui::Rect { 0, 0, 200, 80 });
    let x = t.nodes[one].bounds;
    let y = t.nodes[two].bounds;
    assert(x.y + a == y.y + b);
    assert(abs(small.ink_bottom(x) - large.ink_bottom(y)) <= 1);
}

fn paragraph_grid() {
    var cache = shaping::Labels { font: shaping::make_font(embed_file("../apps/story/assets/LatinMedium.ttf"), 14), .. };
    defer cache.dispose_labels();
    var edit = kgpui::Editor { .. };
    var text = kgpui::TextLayout { .. };
    var edges: f32[>..<]             = [];
    var rows:  kgpui::TextLine[>..<] = [];
    let ctx = ui::Context { .. };
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { .. });
    let grid = tree.add(root, 2, kgpui::Style { flow: kgpui::Flow.Grid { 2, 20 }, gap: 3, .. });
    let label = tree.add(grid, 3, kgpui::Style { .. });
    assert(tree.grid_columns(grid, [kgpui::fr(1), kgpui::fr(1, 10)]));
    assert(tree.grid_rows(grid, [kgpui::auto_track()]));
    var changes = 0;
    for sample in ["officeofficeoffice", "سلامسلامسلام", "ببببببببببببببببب", "AVATARAVATAR", "ToToToToTo", "مرحبابالعالممرحبابالعالم"] {
        assert(edit.load_text(sample) && edit.plan_rows(edges, 0, rows));
        assert(shaping::row_edges(cache.font, edit, rows, edges));
        assert(tree.measure_paragraph(label, edit, edges, 20));
        for step in 120 {
            let view = kgpui::Rect { 0, 0, 23 + step * 0.25, 2000 };
            tree.layout(view);
            let box = tree.nodes[label].bounds;
            assert(cache.measure_rows(ctx, text, edit, box.w, 20));
            for line in text.lines { assert(line.end - line.start <= 1 || line.width <= box.w); }
            let change = tree.fit_paragraph(label, edit, text);
            assert(change >= 0);
            if change > 0 {
                changes++;
                tree.layout(view);
                assert(tree.nodes[label].bounds.h == text.lines.len * 20 && tree.nodes[grid].bounds.h == text.lines.len * 20);
                assert(tree.fit_paragraph(label, edit, text) == 0);
            }
        }
        tree.layout(kgpui::Rect { 0, 0, 30, 2000 });
        assert(tree.fit_paragraph(label, edit, text) < 0);
        assert(edit.load_text(sample) && tree.fit_paragraph(label, edit, text) < 0);
    }
    assert(changes > 0);
    assert(tree.grid_columns(grid, [kgpui::auto_track(), kgpui::fr(1, 10)]));
    for sample in ["office IME 中文 123", "abc مرحبا! 👩‍💻\r\nאב", "A é fi\n\nB\n"] {
        assert(edit.load_text(sample));
        assert(edit.plan_rows(edges, 0, rows));
        assert(shaping::row_edges(cache.font, edit, rows, edges));
        assert(tree.measure_paragraph(label, edit, edges, 20));
        for width in [64, 110, 280, 64] {
            tree.layout(kgpui::Rect { 0, 0, width, 300 });
            let box = tree.nodes[label].bounds;
            assert(cache.measure_rows(ctx, text, edit, box.w, 20));
            assert(text.lines.len * 20 == box.h && box.h == tree.nodes[grid].bounds.h);
        }
    }
}

fn dictionary_layout() {
    var cache = shaping::Labels { font: shaping::make_font(embed_file("../apps/story/assets/LatinMedium.ttf"), 14), .. };
    defer cache.dispose_labels();
    var edit = kgpui::Editor { .. };
    var t = kgpui::TextLayout { .. };
    let ctx = ui::Context { .. };
    for word in ["ภาษาไทย", "ພາສາລາວ", "ភាសាខ្មែរ", "မြန်မာဘာသာ"] {
        assert(edit.load_text(str("👩‍💻", word, word)));
        let middle = edit.units[1] + (edit.units[edit.units.len - 1] - edit.units[1]) / 2;
        let boundary = edit.grapheme_offset(middle, false);
        assert(edit.needs_dictionary());
        shaping::prepare_dictionary(edit);
        assert(edit.breaks[edit.boundaries[boundary]] == 1);
        let revision = edit.revision;
        assert(cache.measure_rows(ctx, t, edit, 75, 20));
        assert(edit.revision == revision && t.lines.len > 1);
        for line in t.lines { assert(line.end - line.start <= 1 || line.width <= 75); }
    }
    assert(edit.load_text("ภาษาไทยภาษาไทย"));
    var edges: f32[>..<]             = [];
    var rows:  kgpui::TextLine[>..<] = [];
    assert(edit.plan_rows(edges, 0, rows));
    assert(shaping::row_edges(cache.font, edit, rows, edges));
    assert(edit.breaks[edit.boundaries[4]] == 1 && edit.breaks[edit.boundaries[7]] == 1);
    let wrap = edges[2 * 5 + 1];
    assert(cache.measure_rows(ctx, t, edit, wrap, 20));
    assert(t.lines[0].end == 4);
    assert(edit.replace_range(0, 1, "ภ") && edit.needs_dictionary());
    assert(cache.measure_rows(ctx, t, edit, wrap, 20) && t.lines[0].end == 4);
}

fn rtl_shaping(trace: bool) {
    let face = embed_file("../apps/story/assets/LatinMedium.ttf");
    var cache = shaping::Labels { font: shaping::make_font(face, 14), .. };
    defer cache.dispose_labels();
    var line = shaping::Line { font: shaping::make_font(face, 14), .. };
    defer line.dispose();
    var t = kgpui::TextLayout { .. };
    var e = kgpui::Editor { .. };
    var scene = kgpui::Scene { .. };
    let ctx = ui::Context { .. };
    let view = kgpui::Rect { 0, 0, 328, 240 };
    e.set_direction(kgpui::Direction.Rtl);
    for sample in ["abc אבג 12 B", "שלום 123 abc", "(abc) مرحبا!", "123 אבג", "abc!", "A 👩‍💻 שלום", "שלום!", "אBא", "א1א", "א-A!", "1 אב", "Aא"] {
        assert(e.load_text(sample) && line.measure(ctx, t, e, 20));
        assert(t.rtl[0] && line.rtl);
        var row: u8[>..] = [];
        for c in t.visual { row.append(str(" ", if c.rtl { -1 - c.index } else { c.index })); }
        if trace { print("rtl|", sample, "|", row); }
    }
    // Check split carets around single-cell runs and trailing spaces.
    let alphabet = ["A", "א", "1", "!", "ب", " ", "中"];
    for rtl in [false, true] {
        e.set_direction(if rtl { kgpui::Direction.Rtl } else { kgpui::Direction.Ltr });
        for a in alphabet {
            for b in alphabet {
                for c in alphabet {
                    assert(e.load_text(str(a, b, c)) && line.measure(ctx, t, e, 20));
                    var row: u8[>..] = [];
                    for cell in t.visual {
                        assert(cell.right > cell.left);
                        let middle = (cell.left + cell.right) / 2;
                        let before = t.hit_text((cell.left + middle) / 2, 0);
                        let after = t.hit_text((cell.right + middle) / 2, 0);
                        assert(t.caret_rect(before).x == cell.left && t.caret_rect(after).x == cell.right);
                        row.append(str(" ", if cell.rtl { -1 - cell.index } else { cell.index }));
                    }
                    if trace { print(if rtl { "rtl|" } else { "" }, e.text, "|", row); }
                }
            }
        }
    }
    assert(e.load_text("abc אבג 12 B"));
    for i in 4 {
        let rtl = i == 1 || i == 2;
        e.set_direction(if rtl { kgpui::Direction.Rtl } else { kgpui::Direction.Ltr });
        assert(line.measure(ctx, t, e, 20) && line.rtl == rtl);
        assert(t.visual[0].index == (if rtl { 11 } else { 0 }));
        scene.reset();
        assert(t.paint_text(e, scene, kgpui::Point { 0, 0 }, view, kgpui::gray(0), kgpui::gray(128), false));
        let version = cache.serial;
        assert(cache.prepare_labels(ctx, scene, 10) && cache.records[0].rtl == rtl);
        assert(cache.serial == version + (if i == 2 { 0 } else { 1 }));
    }
    e.set_direction(kgpui::Direction.Auto);
    assert(e.load_text("אבג 1234567890 abc!\nabc אבג"));
    assert(cache.measure_rows(ctx, t, e, 45, 20));
    assert(t.lines.len >= 4 && t.rtl[0] && t.rtl[1] && !t.rtl[t.lines.len - 1]);
    assert(t.caret_rect(kgpui::Caret { 0, false }).x == 45);
    scene.reset();
    assert(t.paint_text(e, scene, kgpui::Point { 0, 0 }, view, kgpui::gray(0), kgpui::gray(128), false));
    assert(cache.prepare_labels(ctx, scene, 10));
    for i in cache.records.len { assert(cache.records[i].rtl == t.rtl[i]); }

    let override = [0xe2 as u8, 0x80, 0xae];
    let pop = [0xe2 as u8, 0x80, 0xac];
    let sep = [0xe2 as u8, 0x80, 0xa8];
    for split in ["", sep] {
        assert(e.load_text(str(override, "MMMM", split, "abcdefghijk", pop, "XY")));
        assert(cache.measure_rows(ctx, t, e, if split.len == 0 { 42.0 } else { 150.0 }, 20));
        assert(t.runs.len > 0);
        for run in t.runs {
            if !run.rtl { continue; }
            for i in run.start..run.end {
                assert(t.advances[i] > t.trailing[i]);
                let mid = (t.advances[i] + t.trailing[i]) / 2;
                assert(t.hit_text((mid + t.advances[i]) / 2, run.row * 20 + 10).index == i);
                assert(t.hit_text((mid + t.trailing[i]) / 2, run.row * 20 + 10).index == i + 1);
            }
        }
        assert(t.advances[t.advances.len - 2] < t.trailing[t.advances.len - 2]);
        scene.reset();
        assert(t.paint_text(e, scene, kgpui::Point { 0, 0 }, view, kgpui::gray(0), kgpui::gray(128), false));
        assert(cache.prepare_labels(ctx, scene, 10));
    }

    // Compare the actual second-row Core Text texture against an independently
    // shaped visual reference. A logical-order control checks test sensitivity.
    var reference: u8[>..<] = [];
    for pass in 3 {
        let suffix = "abcdef";
        let source = if pass == 1 { str(override, "MMMM", sep, suffix) } else if pass == 0 { str("MMMM", sep, override, suffix) } else { str("MMMM", sep, suffix) };
        assert(e.load_text(source) && cache.measure_rows(ctx, t, e, 150, 20));
        scene.reset();
        assert(t.paint_text(e, scene, kgpui::Point { 0, 0 }, view, kgpui::gray(0), kgpui::gray(128), false));
        assert(cache.prepare_labels(ctx, scene, 10) && scene.commands.len == 2);
        match scene.commands[1].paint {
            Image im => {
                let pixels = scene.bytes[im.start..im.start + 4 * im.width * im.height];
                if pass == 0 { reference.append(pixels); }
                else { assert((reference == pixels) == (pass == 1)); }
            },
            _ => { assert(false); },
        }
    }
}
