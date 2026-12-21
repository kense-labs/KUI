import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import std;

fn main() {
    percentage_tracks();
    unicode_paragraph();
    measured_paragraph();
    intrinsic_ranges();
    span_groups();
    fractional_tracks();
    mixed_tracks();
    baseline_grid();
    flex_grid_baselines();
    percentage_rows();
    implicit_tracks();
    repeated_content();
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { scroll: true, .. });
    let grid = t.add(root, 2, kgpui::Style { min_track: 18, flow: kgpui::Flow.Grid { 8, 14 }, gap: 2, .. });
    for i in 64 {
        let item = t.add(grid, i + 3, kgpui::Style { col_span: (i * 7) % 5 + 1, row_span: (i * 11) % 4 + 1, .. });
        t.interact(item, true, true);
    }
    for width in 18..201 {
        t.layout(kgpui::Rect { 0, 0, width, 60 });
        let cols = min(8, (width + 2) / 20);
        var occupied = [false; 2048];
        var cursor = 0;
        var bottom = 0;
        for i in 64 {
            let n = t.nodes[i + 2];
            let span = min(n.style.col_span, cols);
            while true {
                var fits = cursor % cols + span <= cols;
                for j in span { if occupied[cursor + j] { fits = false; } }
                if fits { break; }
                cursor++;
            }
            assert(n.grid_col == cursor % cols && n.grid_row == cursor / cols);
            assert(n.bounds.y == n.grid_row * 16 && n.bounds.x + n.bounds.w <= width + 0.001);
            for y in n.style.row_span {
                for x in span {
                    let slot = cursor + y * cols + x;
                    assert(!occupied[slot]);
                    occupied[slot] = true;
                }
            }
            bottom = max(bottom, n.grid_row + n.style.row_span);
            cursor += span;
        }
        assert(t.nodes[grid].bounds.h == bottom * 16 - 2);
        assert(t.nodes[root].limit == bottom * 16 - 62);
    }
    print("Adaptive grid placement passed");
}

fn mixed_tracks() {
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Grid { 4, 11 }, gap: 3, scroll: true, .. });
    assert(t.grid_columns(root, [kgpui::fixed_track(30), kgpui::auto_track(20, 70), kgpui::fr(1, 40, 120), kgpui::fr(2, 20, 100)]));
    assert(t.grid_rows(root, [kgpui::fixed_track(20), kgpui::auto_track(10, 80), kgpui::fr(1, 10)]));
    assert(!t.grid_columns(root, [kgpui::fr(1)]));
    assert(!t.grid_rows(root, [kgpui::fr(-1)]));
    for i in 16 {
        let child = t.add(root, i + 2, kgpui::Style { .. });
        t.nodes[child].content = kgpui::Size { if i == 5 { 56.0 } else { 4.0 }, if i == 6 { 32.0 } else { 7.0 } };
        t.interact(child, true, true);
    }
    for width in 500 {
        t.layout(kgpui::Rect { 0, 0, width, 200 });
        let free: f32 = width - 95;
        let a:    f32 = if free <= 120 { 40.0 } else if free <= 150 { free / 3 } else { min(120.0, free - 100) };
        let b:    f32 = clamp(free - a, 20.0, 100.0);
        assert(t.nodes[1].bounds.w == 30 && t.nodes[2].bounds.w == 56);
        assert(abs(t.nodes[3].bounds.w - a) < 0.001 && abs(t.nodes[4].bounds.w - b) < 0.001);
        assert(abs(t.nodes[4].bounds.x - 95 - a) < 0.001);
        assert(t.nodes[1].bounds.h == 20 && t.nodes[5].bounds.h == 32 && t.nodes[9].bounds.h == 128);
        assert(t.nodes[13].bounds.y == 189 && t.nodes[13].bounds.h == 11);
    }
    t.layout(kgpui::Rect { 0, 0, 300, 60 });
    assert(t.nodes[root].limit == 22);
    t.set_offset(root, 22);
    assert(t.nodes[13].bounds.y == 49 && t.targets[12].bounds.h == 11);
    var state = kgpui::State { .. };
    let changed = t.rebuild(state, kgpui::Rect { 0, 0, 300, 200 }) { draft =>
        let parent = draft.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Grid { 3, 10 }, gap: 5, .. });
        let first = draft.add(parent, 2, kgpui::Style { col_span: 2, .. });
        draft.nodes[first].content = kgpui::Size { 95, 32 };
        let other = draft.add(parent, 3, kgpui::Style { .. });
        draft.grid_columns(parent, [kgpui::auto_track(0, 20), kgpui::auto_track(), kgpui::fr(1)])
    };
    assert(changed && t.nodes[1].bounds.w == 95 && t.nodes[2].bounds.w == 200);
    print("Constrained grid tracks and spanning content passed");
}

fn implicit_tracks() {
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Grid { 2, 1 }, gap: 2, scroll: true, .. });
    assert(t.grid_columns(root, [kgpui::fixed_track(30), kgpui::fixed_track(40)]));
    assert(t.grid_rows(root, [kgpui::fixed_track(7), kgpui::fixed_track(11)]));
    assert(t.grid_auto_columns(root, [kgpui::fixed_track(11), kgpui::fixed_track(13), kgpui::fixed_track(17)]));
    assert(t.grid_auto_rows(root, [kgpui::fixed_track(4), kgpui::fixed_track(9)]));
    assert(!t.grid_auto_rows(root, [kgpui::fr(-1)]));
    let lead = t.add(root, 2, kgpui::Style { col_start: -5, row_start: -6, .. });
    let tall = t.add(root, 3, kgpui::Style { col_start: 1, row_start: 1, col_span: 4, row_span: 1000000, .. });
    let shade = t.add(root, 4, kgpui::Style { abs_col_end: 1, abs_row_end: 1, col_start: -5, row_start: -6,
            offsets: kgpui::Insets { kgpui::px(0), kgpui::px(0), kgpui::px(0), kgpui::px(0) }, position: kgpui::absolute(), .. });
    let view = kgpui::Rect { 0, 0, 200, 60 };
    t.layout(view);
    assert(t.nodes[lead].bounds.w == 13 && t.nodes[lead].bounds.h == 9);
    assert(t.nodes[tall].bounds.x == 34 && t.nodes[tall].bounds.y == 28);
    assert(t.nodes[tall].bounds.w == 100 && t.nodes[tall].bounds.h == 8500003);
    assert(t.nodes[shade].bounds.w == 32 && t.nodes[shade].bounds.h == 26);
    assert(t.nodes[root].limit == 8500031 - 60);
    t.nodes[lead].hidden = true;
    t.layout(view);
    assert(t.nodes[tall].bounds.x == 0 && t.nodes[tall].bounds.y == 0);
    assert(t.nodes[shade].bounds.w == 0 && t.nodes[shade].bounds.h == 0);
    print("Negative grid lines, oversized spans and one million periodic rows passed");
}

fn repeated_content() {
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Grid { 1, 5 }, gap: 1, .. });
    assert(t.grid_auto_columns(root, [kgpui::auto_track(8, 30), kgpui::fixed_track(9)]));
    assert(t.grid_auto_rows(root, [kgpui::auto_track(5, 25), kgpui::fixed_track(7)]));
    let a = t.add(root, 2, kgpui::Style { col_start: -4, row_start: -3, .. });
    let b = t.add(root, 3, kgpui::Style { col_start: 2, row_start: 1, .. });
    t.nodes[a].content = kgpui::Size { 100, 14 };
    t.nodes[b].content = kgpui::Size { 20, 40 };
    let view = kgpui::Rect { 0, 0, 120, 60 };
    t.layout(view);
    assert(t.nodes[a].bounds.w == 30 && t.nodes[a].bounds.h == 14);
    assert(t.nodes[b].bounds.x == 100 && t.nodes[b].bounds.w == 20);
    assert(t.nodes[b].bounds.y == 23 && t.nodes[b].bounds.h == 25);
    assert(t.grid_auto_rows(root, [kgpui::fixed_track(3)]));
    t.layout(view);
    assert(t.nodes[b].bounds.y == 8 && t.nodes[b].bounds.h == 3);
    print("Implicit content tracks and pattern changes passed");
}

fn baseline_grid() {
    var tree = kgpui::Tree { .. };
    let row = tree.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Grid { 2, 12 }, align: kgpui::Align.Baseline, .. });
    assert(tree.grid_auto_rows(row, [kgpui::auto_track()]));
    let a = tree.add(row, 2, kgpui::Style { baseline: 8, basis: 18, .. });
    let b = tree.add(row, 3, kgpui::Style { baseline: 20, basis: 22, .. });
    let c = tree.add(row, 4, kgpui::Style { basis: 10, .. });
    let viewport = kgpui::Rect { 0, 0, 100, 80 };
    tree.layout(viewport);
    assert(tree.nodes[a].bounds.y == 12 && tree.nodes[b].bounds.y == 0);
    assert(tree.nodes[c].bounds.y == 30 && tree.nodes[row].intrinsic.height == 40);
    tree.nodes[b].style.align_self = kgpui::Align.Start;
    tree.layout(viewport);
    assert(tree.nodes[a].bounds.y == 0 && tree.nodes[c].bounds.y == 22);
    print("Grid baseline groups and automatic row sizing passed");
}

fn flex_grid_baselines() {
    var tree = kgpui::Tree { .. };
    let grid = tree.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Grid { 2, 48 }, align: kgpui::Align.Baseline, .. });
    let row = tree.add(grid, 2, kgpui::Style { flow: kgpui::Flow.Row, align: kgpui::Align.Baseline, wrap: true, .. });
    let peer = tree.add(grid, 3, kgpui::Style { baseline: 15, basis: 20, .. });
    let a = tree.add(row, 4, kgpui::Style { baseline: 8, basis: 30, cross: 12, .. });
    let b = tree.add(row, 5, kgpui::Style { baseline: 20, basis: 30, cross: 24, .. });
    for width in [80, 160, 80] {
        tree.layout(kgpui::Rect { 0, 0, width, 100 });
        // The grid shim uses the min-content baseline at both widths.
        assert(tree.nodes[row].bounds.y == 7 && tree.nodes[peer].bounds.y == 0);
        assert(tree.nodes[a].bounds.y == (if width == 80 { 7 } else { 19 }));
        assert(tree.nodes[b].bounds.y == (if width == 80 { 19 } else { 7 }));
    }
    tree.nodes[row].style.baseline = 22;
    tree.layout(kgpui::Rect { 0, 0, 80, 100 });
    assert(tree.nodes[row].bounds.y == 0 && tree.nodes[peer].bounds.y == 7);
}

fn percentage_rows() {
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { .. });
    let grid = t.add(root, 2, kgpui::Style { flow: kgpui::Flow.Grid { 1, 20 }, gap: 4, .. });
    assert(t.grid_rows(grid, [kgpui::auto_track(), kgpui::fixed_track(32)]));
    let row = t.add(grid, 3, kgpui::Style { flow: kgpui::Flow.Row, fraction: 0.5, gap: 4, wrap: true, .. });
    let first = t.add(row, 4, kgpui::Style { basis: 40, cross: 20, .. });
    let last = t.add(row, 5, kgpui::Style { basis: 40, cross: 30, .. });
    let ratio = t.add(grid, 6, kgpui::Style { aspect_ratio: 2, fraction: 0.75, .. });
    for width in [83, 84, 83] {
        t.layout(kgpui::Rect { 0, 0, width, 200 });
        let natural = if width < 84 { 54 } else { 30 };
        assert(t.nodes[grid].bounds.h == natural + 36);
        assert(t.nodes[row].bounds.h == natural * 0.5);
        assert(t.nodes[last].bounds.y == (if width < 84 { 24 } else { 0 }));
        assert(t.nodes[ratio].bounds.y == natural + 4);
        assert(t.nodes[ratio].bounds.w == 48 && t.nodes[ratio].bounds.h == 24);
    }
}

fn fractional_tracks() {
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Grid { 2, 1 }, .. });
    let span = t.add(root, 2, kgpui::Style { col_span: 2, .. });
    t.nodes[span].content = kgpui::Size { 100, 20 };
    assert(t.grid_columns(root, [kgpui::fr(1, 0, 20), kgpui::fr(1)]));
    t.layout(kgpui::Rect { 0, 0, 100, 40 });
    assert(t.nodes[root].intrinsic.width == 100);
    assert(t.grid_columns(root, [kgpui::fr(0.5, 40), kgpui::fr(0.25)]));
    t.layout(kgpui::Rect { 0, 0, 60, 40 });
    assert(t.nodes[span].bounds.w == 45);
    t.layout(kgpui::Rect { 0, 0, 120, 40 });
    assert(t.nodes[span].bounds.w == 90);
    print("Fractional shares, frozen minima and intrinsic caps passed");
}

fn intrinsic_ranges() {
    // Exhaust the narrowest two ranges at different times, with a fixed
    // track between the two flexible items.
    for space in 0..151 {
        var sizes = [60.0 as f32, 7, 25, 18];
        kgpui::fit_intrinsic([10.0 as f32, 7, 15, 14], sizes, space);
        let free = max(0.0, min(64.0, space - 46.0));
        let share = if free <= 12 { free / 3 } else if free <= 24 { (free - 4) / 2 } else { free - 14 };
        assert(abs(sizes[0] - 10 - share) < 0.0001 && sizes[1] == 7);
        assert(abs(sizes[2] - 15 - min(10.0, share)) < 0.0001);
        assert(abs(sizes[3] - 14 - min(4.0, share)) < 0.0001);
    }
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Grid { 1, 60 }, justify: kgpui::Justify.Stretch, gap: 4, .. });
    assert(tree.grid_columns(root, [kgpui::fixed_track(10)]));
    let row = tree.add(root, 2, kgpui::Style { col_start: 2, flow: kgpui::Flow.Row, gap: 3, wrap: true, .. });
    let a = tree.add(row, 3, kgpui::Style { basis: 24, cross: 10, .. });
    let b = tree.add(row, 4, kgpui::Style { basis: 30, cross: 12, .. });
    let rest = tree.add(root, 5, kgpui::Style { col_start: 3, .. });
    for small in [true, false, true] {
        let keyword = if small { kgpui::min_content_track() } else { kgpui::max_content_track() };
        assert(tree.grid_auto_columns(root, [keyword, kgpui::fr(1, 5)]));
        tree.layout(kgpui::Rect { 0, 0, 120, 60 });
        let width = if small { 30 } else { 57 };
        assert(tree.nodes[row].bounds.w == width && tree.nodes[b].bounds.y == (if small { 13 } else { 0 }));
        assert(tree.nodes[root].min_content_width == width + 23);
        assert(tree.nodes[rest].bounds.x == width + 18 && tree.nodes[rest].bounds.w == 102 - width);
    }
    print("Intrinsic range allocation and implicit min/max content tracks passed");
}

fn span_groups() {
    let auto = kgpui::auto_track();
    for reversed in [false, true] {
        var tree = kgpui::Tree { .. };
        let grid = tree.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Grid { 3, 20 }, .. });
        assert(tree.grid_columns(grid, [auto, auto, auto]));
        // A 3-track request is processed last, even if submitted first.
        let wide = tree.add(grid, 2, kgpui::Style { col_start: 1, row_start: 1, col_span: 3, cross: 180, .. });
        for i in 2 {
            let left = if reversed { 2 - i } else { i + 1 };
            let child = tree.add(grid, 3 + i, kgpui::Style { col_start: left, row_start: 1, col_span: 2, cross: if left == 1 { 80 } else { 100 }, .. });
        }
        let probes = tree.nodes.len;
        for i in 3 { let probe = tree.add(grid, i + 5, kgpui::Style { col_start: i + 1, row_start: 2, .. }); }
        tree.layout(kgpui::Rect { 0, 0, 180, 40 });
        assert(abs(tree.nodes[probes].bounds.w - (40 + 40.0 / 3)) < 0.001);
        assert(abs(tree.nodes[probes + 1].bounds.w - (50 + 40.0 / 3)) < 0.001);
        assert(abs(tree.nodes[probes + 2].bounds.w - (50 + 40.0 / 3)) < 0.001);
        tree.nodes[wide].hidden = true;
        tree.layout(kgpui::Rect { 0, 0, 180, 40 });
        assert(tree.nodes[probes].bounds.w == 40 && tree.nodes[probes + 1].bounds.w == 50 && tree.nodes[probes + 2].bounds.w == 50);
    }
    var sizes = [0.0 as f32, 0, 10];
    var requests = [kgpui::TrackContribution { 3, 0, 3, 110, 0 }];
    kgpui::grow_spans([kgpui::auto_track(0, 20), auto, auto], sizes, requests);
    assert(sizes[0] == 20 && sizes[1] == 80 && sizes[2] == 10);
    print("Equal-span order independence, deferred growth and capped redistribution passed");
}

fn measured_paragraph() {
    var edit = kgpui::Editor { .. };
    assert(edit.load_text("ab cd\r\n\nאב\n"));
    let edges = [0 as f32, 10, 10, 20, 20, 30, 30, 40, 40, 50, 0, 0, 0, 0, 20, 10, 10, 0, 0, 0];
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { .. });
    let grid = t.add(root, 2, kgpui::Style { flow: kgpui::Flow.Grid { 2, 10 }, .. });
    assert(t.grid_columns(grid, [kgpui::auto_track(), kgpui::fr(1, 10)]));
    assert(t.grid_rows(grid, [kgpui::auto_track()]));
    let label = t.add(grid, 3, kgpui::Style { inset_x: 2, inset_y: 1, .. });
    assert(t.measure_paragraph(label, edit, edges, 18));
    assert(!t.measure_paragraph(label, edit, edges[0..4], 18));
    assert(!t.measure_paragraph(label, edit, edges, 0));
    assert(!t.measure_paragraph(grid, edit, edges, 18));
    var rows: kgpui::TextLine[>..<] = [];
    for width in [44, 63, 64, 100, 44] {
        t.layout(kgpui::Rect { 0, 0, width, 200 });
        let r = t.nodes[label].bounds;
        assert(t.nodes[label].min_content_width == 34 && t.nodes[label].intrinsic.width == 54);
        assert(r.w == (if width > 64 { 54 } else { width - 10 }));
        assert(edit.plan_rows(edges, r.w - 4, rows));
        assert(rows.len == (if width >= 64 { 4 } else { 5 }));
        assert(r.h == 2 + 18 * rows.len && t.nodes[grid].bounds.h == r.h);
    }
    // The tree owns a copy. Later editor changes require an explicit rebind.
    assert(edit.load_text("👩‍💻x"));
    t.layout(kgpui::Rect { 0, 0, 44, 200 });
    assert(t.nodes[label].bounds.h == 92);
    let capacity = t.clusters.len;
    for i in 100 { assert(t.measure_paragraph(label, edit, [0 as f32, 20, 20, 30], 16)); }
    assert(t.clusters.len == capacity);
    t.layout(kgpui::Rect { 0, 0, 44, 200 });
    assert(t.nodes[label].bounds.h == 18);
    var state = kgpui::State { .. };
    let ok = t.rebuild(state, kgpui::Rect { 0, 0, 19, 100 }) { draft =>
        let parent = draft.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Row, align: kgpui::Align.Start, .. });
        let item = draft.add(parent, 2, kgpui::Style { basis: 19, .. });
        draft.measure_paragraph(item, edit, [0 as f32, 20, 20, 30], 16)
    };
    assert(ok && t.nodes[1].bounds.h == 32);
    assert(edit.load_text("") && t.measure_paragraph(1, edit, [], 16));
    t.layout(kgpui::Rect { 0, 0, 19, 100 });
    assert(t.nodes[1].bounds.h == 16);
    assert(t.add(1, 3, kgpui::Style { .. }) < 0);
    assert(t.clear_paragraph(1) && t.add(1, 3, kgpui::Style { .. }) == 2);
    print("Measured paragraph widths, reflow, bidi edges and rebuild passed");
}

fn unicode_paragraph() {
    var edit = kgpui::Editor { .. };
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { .. });
    let label = t.add(root, 2, kgpui::Style { .. });
    let edges = [0 as f32, 10, 10, 20, 20, 30, 30, 40, 40, 50];
    var rows: kgpui::TextLine[>..<] = [];
    var plain = kgpui::TextLayout { .. };
    assert(edit.load_text("甲乙丙，丁"));
    assert(t.measure_paragraph(label, edit, edges, 16));
    assert(t.nodes[label].paragraph.minimum == 20);
    assert(edit.plan_rows(edges, 30, rows) && rows.len == 2 && rows[0].end == 2);
    let ok = plain.typeset(edit, 30, 16) { cluster => 10.0 };
    assert(ok && plain.lines[0].end == 2 && plain.lines[1].width == 30);
    assert(edit.replace_range(3, 4, "戊"));
    assert(edit.plan_rows(edges, 30, rows) && rows[0].end == 3);
    assert(edit.undo() && edit.plan_rows(edges, 30, rows) && rows[0].end == 2);
    assert(edit.load_text("甲（乙）丙"));
    assert(edit.plan_rows(edges, 30, rows) && rows.len == 3 && rows[0].end == 1 && rows[1].end == 4);
    assert(t.measure_paragraph(label, edit, edges, 16) && t.nodes[label].paragraph.minimum == 30);
    t.layout(kgpui::Rect { 0, 0, 30, 200 });
    assert(t.nodes[label].bounds.h == 48);
    assert(edit.load_text("甲A B乙"));
    assert(edit.plan_rows(edges, 30, rows) && rows[0].end == 1 && rows[1].end == 4);
    assert(edit.load_text("甲🇨🇳👩‍💻甲乙"));
    assert(edit.plan_rows(edges, 20, rows) && rows.len == 3 && rows[0].end == 2);
    let separators = [65 as u8, 11, 12, 194, 133, 226, 128, 168, 226, 128, 169, 13, 10, 66];
    assert(edit.load_text(separators) && edit.plan_rows([], 0, rows));
    assert(rows.len == 7 && rows[0].end == 1 && rows[6].start == 7 && rows[6].end == 8);
    var zeros: f32[>..<] = [];
    zeros.resize(16, 0);
    assert(plain.shape_rows(edit, rows, zeros, 16));
    print("Unicode CJK punctuation, glue, emoji, mandatory breaks and undo passed");
}

fn percentage_tracks() {
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Grid { 1, 1 }, gap: 2, inset_x: 3, inset_y: 4, .. });
    let half = kgpui::percent_track(0.5);
    let quarter = kgpui::percent_track(0.25);
    assert(t.grid_columns(root, [half]) && t.grid_rows(root, [quarter]));
    assert(t.grid_auto_columns(root, [quarter, kgpui::fixed_track(7)]));
    assert(t.grid_auto_rows(root, [half, kgpui::fixed_track(5)]));
    assert(!t.grid_rows(root, [kgpui::percent_track(-1)]));
    let a = t.add(root, 2, kgpui::Style { col_start: -3, row_start: -3, .. });
    let b = t.add(root, 3, kgpui::Style { col_start: 1, row_start: 1, .. });
    let c = t.add(root, 4, kgpui::Style { col_start: 2, row_start: 2, .. });
    for w in [160, 80, 240, 160] {
        t.layout(kgpui::Rect { 0, 0, w + 6, w + 8 });
        let first = t.nodes[a].bounds;
        let mid = t.nodes[b].bounds;
        let last = t.nodes[c].bounds;
        assert(first.w == 7 && first.h == 5);
        assert(mid.x == 12 && mid.y == 11 && mid.w == w / 2 && mid.h == w / 4);
        assert(last.x == 14 + w / 2 && last.y == 13 + w / 4 && last.w == w / 4 && last.h == w / 2);
    }
    assert(t.grid_columns(root, [kgpui::percent_track(1.25)]));
    assert(t.grid_rows(root, [kgpui::percent_track(0)]));
    t.layout(kgpui::Rect { 0, 0, 166, 168 });
    assert(t.nodes[b].bounds.w == 200 && t.nodes[b].bounds.h == 0);
    assert(t.grid_columns(root, [kgpui::fixed_track(31)]));
    assert(t.grid_rows(root, [kgpui::fixed_track(17)]));
    t.layout(kgpui::Rect { 0, 0, 166, 168 });
    assert(t.nodes[b].bounds.w == 31 && t.nodes[b].bounds.h == 17);
    print("Explicit and periodic percentage tracks, padding, overflow and replacement passed");
}
