import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
fn main() {
    deep_layout();
    var t = kgpui::Tree { .. };
    let root = t.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Row, inset_x: 10, .. });
    let side = t.add(root, 2, kgpui::Style { basis: 100, .. });
    let pane = t.add(root, 3, kgpui::Style { inset_x: 5, grow: 1, .. });
    let header = t.add(pane, 4, kgpui::Style { basis: 20, .. });
    let body = t.add(pane, 5, kgpui::Style { grow: 1, .. });
    t.interact(side, true, true);
    t.interact(header, true, true);
    t.interact(body, true, true);
    let small = kgpui::Condition { max_width: 400, .. };
    assert(!t.query(root, root, small, kgpui::Style { .. }));
    assert(!t.query(side, pane, small, kgpui::Style { .. }));
    assert(!t.query(root, side, kgpui::Condition { min_width: 10, max_width: 5, .. }, kgpui::Style { .. }));
    assert(t.query(root, side, small, kgpui::Style { .. }, true));
    assert(t.query(root, side, kgpui::Condition { min_width: 350, max_width: 400, .. }, kgpui::Style { basis: 50, .. }));
    assert(t.query(pane, header, kgpui::Condition { min_width: 300, min_height: 120, .. }, kgpui::Style { basis: 60, .. }));
    assert(!t.query(root, header, small, kgpui::Style { .. }));
    for i in 1000 {
        let width = 200 + (i * 71) % 400;
        let height = 100 + i % 50;
        t.layout(kgpui::Rect { 0, 0, width, height });
        let bar = if width < 370 { 0 } else if width < 420 { 50 } else { 100 };
        assert(t.nodes[side].active == (bar > 0));
        assert(t.targets.len == (if bar == 0 { 2 } else { 3 }));
        assert(t.nodes[pane].bounds.w == width - 20 - bar);
        let expected = if width - 30 - bar >= 300 && height >= 120 { 60 } else { 20 };
        assert(t.nodes[header].bounds.h == expected);
        assert(t.nodes[body].bounds.h == height - expected);
        assert(t.targets[t.targets.len - 1].bounds.y == expected);
    }
    print("Nested container queries passed");
}

fn deep_layout() {
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { scroll: true, .. });
    var parent = root;
    for level in 512 {
        let next = tree.add(parent, level + 2, kgpui::Style { inset_y: 1, .. });
        parent = next;
    }
    let stack = tree.add(parent, 1000, kgpui::Style { flow: kgpui::Flow.Stack, .. });
    let column = tree.add(stack, 1001, kgpui::Style { gap: 3, inset_x: 5, .. });
    let grid = tree.add(column, 1002, kgpui::Style { min_track: 20, flow: kgpui::Flow.Grid { 5, 15 }, .. });
    let row = tree.add(column, 1003, kgpui::Style { flow: kgpui::Flow.Row, wrap: true, .. });
    for i in 10 {
        let cell = tree.add(grid, 1100 + i, kgpui::Style { .. });
        let chip = tree.add(row, 1200 + i, kgpui::Style { basis: 20, cross: 12, .. });
    }
    for width in [30, 50, 70, 110, 90, 30] {
        tree.layout(kgpui::Rect { 0, 0, width, 100 });
        let cols = (width - 10) / 20;
        let rows = (10 + cols - 1) / cols;
        assert(tree.nodes[row].bounds.h == rows * 12 && tree.nodes[grid].bounds.h == rows * 15);
        assert(tree.nodes[stack].bounds.h == rows * 27 + 3);
        assert(tree.nodes[root].limit == 1024 + rows * 27 + 3 - 100);
    }
    print("Deep wrapped row and grid sizing passed");
}
