import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import std;
import os;

fn main() {
    let argv = args();
    if argv.len == 3 {
        let a, ok = parse_int(argv[1]);
        let b, valid = parse_int(argv[2]);
        assert(ok && valid);
        baseline_row(a / 1000.0, b / 1000.0, true);
        return;
    }
    baseline_row(16, 31, false);
    nested_baseline();
    overflow_baseline();
    deep_baseline();
    dense_reference(false);
    dense_reference(true);
    implicit_column_flow();
    absolute_grid();
    right_to_left();
    ratios();
    wrapped_height();
    overlays();
    responsive();
    grid();
    print("Positioned descendants, scroll, hit testing and grid placement passed");
}

fn baseline_row(a: f32, b: f32, trace: bool) {
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { .. });
    let row = t.add(root, 2, kgpui::Style { flow: kgpui::Flow.Row, align: kgpui::Align.Baseline,
            gap: 7, gap_x: kgpui::percent(0.1), gap_y: kgpui::px(3), wrap: true, .. });
    let small = t.add(row, 3, kgpui::Style { baseline: a, basis: 40, cross: 20, .. });
    let large = t.add(row, 4, kgpui::Style { baseline: b, basis: 40, cross: 40, .. });
    let last = t.add(row, 5, kgpui::Style { basis: 40, cross: 10, .. });
    t.layout(kgpui::Rect { 0, 0, 100, 100 });
    let x = t.nodes[small].bounds;
    let y = t.nodes[large].bounds;
    assert(y.x == 50 && abs(x.y + a - y.y - b) < 0.001);
    assert(t.nodes[last].bounds.y == 43 && t.nodes[row].bounds.h == 53);
    if trace { print(x.y, " ", y.y); }
}

fn nested_baseline() {
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { .. });
    let row = t.add(root, 2, kgpui::Style { flow: kgpui::Flow.Row, align: kgpui::Align.Baseline, .. });
    let inner = t.add(row, 3, kgpui::Style { flow: kgpui::Flow.Row, align: kgpui::Align.Baseline, fraction: 0.5, gap: 4, wrap: true, .. });
    let peer = t.add(row, 4, kgpui::Style { baseline: 10, basis: 20, cross: 16, .. });
    let a = t.add(inner, 5, kgpui::Style { baseline: 8, basis: 35, cross: 12, .. });
    let b = t.add(inner, 6, kgpui::Style { baseline: 18, basis: 35, cross: 24, .. });
    for width in [100, 148, 100] {
        t.layout(kgpui::Rect { 0, 0, width, 100 });
        let baseline = t.nodes[peer].bounds.y + 10;
        assert(t.nodes[a].bounds.y + 8 == baseline);
        if width == 100 {
            assert(t.nodes[inner].bounds.h == 40 && t.nodes[b].bounds.y == 18);
        } else {
            assert(t.nodes[inner].bounds.h == 24 && t.nodes[b].bounds.y + 18 == baseline);
        }
    }
    t.nodes[inner].style.baseline = 5;
    t.layout(kgpui::Rect { 0, 0, 100, 100 });
    assert(t.nodes[inner].bounds.y + 5 == t.nodes[peer].bounds.y + 10);
}

// An overflowing line can have a real baseline of -1. Hide and restore the
// second item to ensure the resolved value follows the current visible tree.
fn overflow_baseline() {
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { .. });
    let row = t.add(root, 2, kgpui::Style { flow: kgpui::Flow.Row, align: kgpui::Align.Baseline, .. });
    let inner = t.add(row, 3, kgpui::Style { flow: kgpui::Flow.Row, align: kgpui::Align.Baseline,
        basis: 40, cross: 23, wrap: true, align_content: kgpui::Justify.End, .. });
    let peer = t.add(row, 4, kgpui::Style { baseline: 9, basis: 20, cross: 14, .. });
    let a = t.add(inner, 5, kgpui::Style { baseline: 8, basis: 35, cross: 12, .. });
    let b = t.add(inner, 6, kgpui::Style { baseline: 16, basis: 35, cross: 20, .. });
    for hide in [false, true, false] {
        t.nodes[b].hidden = hide;
        t.layout(kgpui::Rect { 0, 0, 100, 100 });
        assert(t.nodes[inner].baseline_resolved);
        assert(t.nodes[inner].measured_baseline == (if hide { 19 } else { -1 }));
        assert(t.nodes[a].bounds.y + 8 == t.nodes[peer].bounds.y + 9);
    }
}

// Widths travel down and baselines back up without recursive layout.
fn deep_baseline() {
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { .. });
    var item = root;
    for i in 8192 {
        item = t.add(item, i + 2, kgpui::Style { flow: kgpui::Flow.Row, align: kgpui::Align.Baseline, fraction: if i > 0 { 1.0 } else { 0.0 }, wrap: i % 2 == 1, .. });
    }
    let a = t.add(item, 10000, kgpui::Style { baseline: 8, basis: 35, cross: 12, .. });
    let b = t.add(item, 10001, kgpui::Style { baseline: 18, basis: 35, cross: 24, .. });
    for width in [60, 70, 60] {
        t.layout(kgpui::Rect { 0, 0, width, 100 });
        assert(t.nodes[1].bounds.h == (if width < 70 { 36 } else { 24 }));
        assert(t.nodes[a].bounds.y + 8 == t.nodes[1].measured_baseline);
        assert(t.nodes[b].bounds.y == (if width < 70 { 12 } else { 0 }));
        assert(t.nodes[1].measured_baseline == (if width < 70 { 8 } else { 18 }));
    }
}

fn absolute_grid() {
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Grid { 3, 10 }, gap: 5, inset_x: 6, inset_y: 4, scroll: true, .. });
    assert(t.grid_rows(root, [kgpui::fixed_track(20); 4]));
    let fill = kgpui::Insets { kgpui::px(0), kgpui::px(0), kgpui::px(0), kgpui::px(0) };
    let panel = t.add(root, 2, kgpui::Style { abs_col_end: 2, abs_row_end: -1, col_start: -1, row_start: 3,
          offsets: fill, position: kgpui::absolute(), .. });
    let label = t.add(panel, 3, kgpui::Style { basis: 15, .. });
    t.interact(label, true, true);
    let view = kgpui::Rect { 10, 10, 112, 58 };
    t.layout(view);
    assert(t.nodes[root].count == 0 && t.nodes[root].limit == 45);
    let r = t.nodes[panel].bounds;
    assert(r.x == 51 && r.y == 64 && r.w == 65 && r.h == 45);
    t.set_offset(root, 45);
    assert(t.nodes[label].bounds.y == 19 && t.targets[0].bounds.y == 19);
    t.layout(view);
    assert(t.nodes[label].bounds.y == 19 && t.nodes[panel].bounds.h == 45);
    // A missing line uses the padding edge without adding a track.
    t.nodes[panel].style.abs_col_end = 20;
    t.nodes[panel].style.col_start = 2;
    t.layout(view);
    assert(t.nodes[panel].bounds.x == 51 && t.nodes[panel].bounds.w == 71);
}

fn implicit_column_flow() {
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { column_flow: true, flow: kgpui::Flow.Grid { 2, 10 }, gap: 2, .. });
    // No explicit rows. The later span must establish the available
    // height before even the first two children are placed.
    let a = t.add(root, 2, kgpui::Style { .. });
    let b = t.add(root, 3, kgpui::Style { .. });
    let c = t.add(root, 4, kgpui::Style { row_span: 2, .. });
    let d = t.add(root, 5, kgpui::Style { .. });
    t.layout(kgpui::Rect { 0, 0, 94, 50 });
    assert(t.nodes[a].bounds.w == 30 && t.nodes[b].bounds.y == 12);
    assert(t.nodes[c].bounds.x == 32 && t.nodes[c].bounds.h == 22);
    assert(t.nodes[d].bounds.x == 64 && t.nodes[d].bounds.y == 0);
    assert(t.grid_rows(root, [kgpui::fixed_track(6); 4]));
    t.layout(kgpui::Rect { 0, 0, 94, 50 });
    assert(t.nodes[a].bounds.w == 46 && t.nodes[b].bounds.y == 8);
    assert(t.nodes[c].bounds.x == 0 && t.nodes[c].bounds.h == 14);
    assert(t.nodes[d].bounds.x == 48 && t.nodes[d].bounds.y == 0);
}

fn overlays() {
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { gap: 5, inset_x: 5, inset_y: 5, scroll: true, .. });
    let body = tree.add(root, 2, kgpui::Style { basis: 60, .. });
    let panel = tree.add(root, 3, kgpui::Style {
        offsets: kgpui::Insets { right: kgpui::px(10), top: kgpui::px(20), .. },
        position: kgpui::absolute(kgpui::percent(0.5), kgpui::px(40)), .. });
    let footer = tree.add(root, 4, kgpui::Style { basis: 10, .. });
    let badge = tree.add(panel, 5, kgpui::Style { basis: 20, .. });
    let distant = tree.add(root, 6, kgpui::Style {
        offsets: kgpui::Insets { top: kgpui::px(150), .. },
        position: kgpui::absolute(kgpui::px(20), kgpui::px(15)), .. });
    for i in [body, panel, footer, badge, distant] { tree.interact(i, true, true); }
    let viewport = kgpui::Rect { 30, 10, 120, 100 };
    tree.layout(viewport);
    assert(tree.nodes[root].count == 2 && tree.nodes[root].intrinsic.height == 85);
    assert(tree.nodes[footer].bounds.y == 80 && tree.nodes[panel].bounds.x == 80);
    assert(tree.targets.len == 5 && tree.targets[2].id == 5 && tree.targets[3].id == 4);
    var state = kgpui::State { .. };
    assert(kgpui::dispatch(state, tree.targets, kgpui::Input { x: 90, y: 35, down: true, up: true, .. }) == 5);
    assert(tree.nodes[root].limit == 70 && tree.targets[4].bounds.h == 0);
    tree.reveal(6);
    assert(tree.nodes[root].offset == 70 && tree.targets[4].bounds.y == 90);
    assert(kgpui::dispatch(state, tree.targets, kgpui::Input { x: 40, y: 95, down: true, up: true, .. }) == 6);
    for i in 140 {
        let offset = i % 71;
        tree.set_offset(root, offset);
        let a = tree.nodes[badge].bounds;
        let b = tree.targets[4].bounds;
        tree.layout(viewport);
        assert(tree.nodes[root].offset == offset && a.y == tree.nodes[badge].bounds.y);
        assert(b.y == tree.targets[4].bounds.y && b.h == tree.targets[4].bounds.h);
    }
    tree.nodes[distant].hidden = true;
    tree.layout(viewport);
    assert(tree.nodes[root].limit == 0 && tree.nodes[root].offset == 0 && tree.targets.len == 4);
}

fn responsive() {
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Row, gap: 5, .. });
    let a = t.add(root, 2, kgpui::Style { basis: 40, .. });
    let b = t.add(root, 3, kgpui::Style { grow: 1, .. });
    let overlay = kgpui::Style { offsets: kgpui::Insets { right: kgpui::px(0), .. }, position: kgpui::absolute(kgpui::px(20), kgpui::px(20)), .. };
    assert(t.query(root, a, kgpui::Condition { max_width: 100, .. }, overlay));
    for i in 80 {
        let width = 80 + i % 2 * 30;
        t.layout(kgpui::Rect { 0, 0, width, 60 });
        assert(t.nodes[b].bounds.w == (if width < 100 { 80 } else { 65 }));
        assert(t.nodes[a].bounds.x == (if width < 100 { 60 } else { 0 }));
        assert(t.order.len == 3 && t.order[1] == a);
    }
}

fn grid() {
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { dense: true, flow: kgpui::Flow.Grid { 3, 1 }, .. });
    let x = t.add(root, 2, kgpui::Style { .. });
    let barrier = t.add(root, 3, kgpui::Style { col_start: 1, row_start: 1, col_span: 3, row_span: 1000000, .. });
    let top = t.add(root, 4, kgpui::Style { col_start: 1, row_start: 1, .. });
    let note = t.add(root, 5, kgpui::Style { position: kgpui::absolute(kgpui::px(10), kgpui::px(10)), .. });
    t.layout(kgpui::Rect { 0, 0, 300, 20 });
    assert(t.nodes[x].grid_row == 1000000 && t.nodes[barrier].bounds.h == 1000000);
    assert(t.nodes[top].grid_col == 0 && t.nodes[note].bounds.w == 10);
    assert(t.nodes[root].count == 3 && t.nodes[root].intrinsic.height == 1000001);
}

// Independent first-fit oracle with one boolean per cell. Includes explicit
// overlaps, dense holes, row spans and different item orders.
fn dense_reference(vertical: bool) {
    for seed in 120 {
        var t = kgpui::Tree { .. };
        let cols = 3 + seed % 7;
        let tracks = if vertical { 4 } else { cols };
        let root = t.add(-1, 1, kgpui::Style { column_flow: vertical, dense: true, flow: kgpui::Flow.Grid { tracks, 1 }, .. });
        if vertical {
            let rows = [kgpui::fixed_track(1); 9];
            assert(t.grid_rows(root, rows[0..cols]));
        }
        var used = [false; 2048];
        for i in 48 {
            let w = 1 + (seed * 11 + i * 7 + i * i) % cols;
            let h = 1 + (seed * 17 + i * 5) % 4;
            let x = if i % 11 == 0 { 1 + (seed + i) % (cols - w + 1) } else { 0 };
            let y = if x > 0 { 1 + (seed * 3 + i) % 14 } else { 0 };
            let style = if vertical { kgpui::Style { col_start: y, row_start: x, col_span: h, row_span: w, .. } }
                  else { kgpui::Style { col_start: x, row_start: y, col_span: w, row_span: h, .. } };
            let item = t.add(root, i + 2, style);
            if x > 0 {
                for j in h { for k in w { used[(y - 1 + j) * cols + x - 1 + k] = true; } }
            }
        }
        t.layout(kgpui::Rect { 0, 0, cols, 200 });
        for i in 1..t.nodes.len {
            let n = t.nodes[i];
            if n.style.col_start != 0 { continue; }
            let w = if vertical { n.style.row_span } else { n.style.col_span };
            let h = if vertical { n.style.col_span } else { n.style.row_span };
            var slot = 0;
            loop {
                var fits = slot % cols + w <= cols;
                if fits {
                    for j in h { for k in w { if used[slot + j * cols + k] { fits = false; } } }
                }
                if fits { break; }
                slot++;
            }
            if vertical { assert(n.grid_row == slot % cols && n.grid_col == slot / cols); }
            else { assert(n.grid_col == slot % cols && n.grid_row == slot / cols); }
            for j in h { for k in w { used[slot + j * cols + k] = true; } }
        }
    }
}

fn wrapped_height() {
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { .. });
    let grid = t.add(root, 2, kgpui::Style { flow: kgpui::Flow.Grid { 2, 10 }, .. });
    assert(t.grid_rows(grid, [kgpui::auto_track()]));
    let cell = t.add(grid, 3, kgpui::Style { flow: kgpui::Flow.Row, gap: 2, wrap: true, .. });
    let floating = t.add(root, 4, kgpui::Style {
        offsets: kgpui::Insets { bottom: kgpui::px(3), .. }, position: kgpui::absolute(kgpui::percent(0.5)),
        flow: kgpui::Flow.Row, gap: 2, wrap: true, .. });
    for parent in [cell, floating] {
        for i in 6 {
            let child = t.add(parent, 10 + parent * 10 + i, kgpui::Style { basis: 20, cross: 10, .. });
        }
    }
    for width in [40, 42, 64, 130, 20] {
        t.layout(kgpui::Rect { 0, 0, width * 2, 200 });
        let fit = (width + 2) / 22;
        let h = (6 + fit - 1) / fit * 12 - 2;
        assert(t.nodes[grid].bounds.h == h && t.nodes[cell].bounds.h == h);
        assert(t.nodes[floating].bounds.h == h && t.nodes[floating].bounds.y == 197 - h);
    }
}

fn right_to_left() {
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { rtl: true, flow: kgpui::Flow.Row, gap: 5, scroll: true, .. });
    for i in 4 {
        let child = t.add(root, i + 2, kgpui::Style { basis: 40, .. });
        t.interact(child, true, true);
    }
    let view = kgpui::Rect { 10, 20, 100, 40 };
    t.layout(view);
    assert(t.nodes[1].bounds.x == 70 && t.nodes[4].bounds.x == -65);
    assert(t.pan_at(80, 30, -20, 0));
    assert(t.nodes[root].offset == 20 && t.nodes[1].bounds.x == 90);
    t.reveal(5);
    assert(t.nodes[root].offset == 75 && t.nodes[4].bounds.x == 10);
    var state = kgpui::State { .. };
    assert(kgpui::dispatch(state, t.targets, kgpui::Input { x: 12, y: 21, down: true, up: true, .. }) == 5);
    t.layout(view);
    assert(t.nodes[4].bounds.x == 10 && t.targets[3].bounds.x == 10);
    t.nodes[root].style.reverse = true;
    t.layout(view);
    assert(t.nodes[4].bounds.x == 70 && t.nodes[1].bounds.x == -65);
    t.reveal(2);
    assert(t.nodes[1].bounds.x == 10 && t.nodes[root].offset == 0);
}

fn ratios() {
    assert(!kgpui::valid_style(kgpui::Style { aspect_ratio: -1, .. }));
    assert(!kgpui::valid_style(kgpui::Style { cross_min: 12, cross_max: 10, .. }));
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { scroll: true, .. });
    let container = t.add(root, 2, kgpui::Style { inset_x: 6, gap: 3, .. });
    let signature = t.add(container, 3, kgpui::Style { aspect_ratio: 600.0 / 260, cross_fraction: 1, .. });
    let card = t.add(container, 4, kgpui::Style { aspect_ratio: 5.0 / 7, cross_fraction: 1, .. });
    for width in [612, 312, 812, 132] {
        t.layout(kgpui::Rect { 0, 0, width, 200 });
        let w: f32 = width - 12;
        assert(abs(t.nodes[signature].bounds.h - w * 260 / 600) < 0.001);
        assert(abs(t.nodes[card].bounds.h - w * 7 / 5) < 0.001);
        assert(abs(t.nodes[container].bounds.h - t.nodes[signature].bounds.h - t.nodes[card].bounds.h - 3) < 0.001);
    }
}
