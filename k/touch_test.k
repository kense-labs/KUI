import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import math;
import std;
fn main() {
    nested_pan();
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { .. });
    tree.interact(root, true, true);
    tree.layout(kgpui::Rect { 0, 0, 200, 200 });
    var input = kgpui::State { .. };
    var t = kgpui::Touches { .. };
    let begin = kgpui::TouchPhase.Begin;
    let move = kgpui::TouchPhase.Move;
    let end = kgpui::TouchPhase.End;
    let cancel = kgpui::TouchPhase.Cancel;
    let a = kgpui::Contact { 1, 2, 10, 10 };
    let b = kgpui::Contact { 2, 2, 20, 10 };
    assert(t.touch(tree, input, begin, a).accepted && input.capture == 1);
    assert(!t.touch(tree, input, begin, a).accepted);
    assert(!t.touch(tree, input, end, b).accepted && input.capture == 1);
    assert(t.touch(tree, input, end, a).action == 1 && input.capture == 0);
    assert(t.touch(tree, input, begin, a).count == 1);
    assert(t.touch(tree, input, move, kgpui::Contact { 1, 2, 12, 13 }).dy == 0);
    assert(t.touch(tree, input, move, kgpui::Contact { 1, 2, 12, 18 }).dy == 8);
    assert(t.touch(tree, input, end, a).action == 0);
    for n in 500 {
        assert(t.touch(tree, input, begin, a).count == 1);
        assert(t.touch(tree, input, begin, b).count == 2 && input.capture == 0);
        let angle: f32 = n * 0.01 - 2.5;
        let len = 1 + n % 30;
        let point = kgpui::Contact { 2, 2, 10 + cos(angle) * len, 10 + sin(angle) * len };
        let result = t.touch(tree, input, move, point);
        assert(abs(result.scale - len / 10.0) < 0.00001 && abs(result.rotation - angle) < 0.00001);
        assert(abs(result.dx - (point.x - b.x) / 2) < 0.00001 && result.count == 2);
        assert(t.touch(tree, input, cancel, a).count == 1);
        assert(t.touch(tree, input, end, b).action == 0 && t.points.len == 0);
    }
    print("Touch identity, pan, pinch, rotation and cancellation passed");
}

fn nested_pan() {
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { scroll: true, .. });
    let strip = tree.add(root, 2, kgpui::Style { flow: kgpui::Flow.Row, basis: 200, scroll: true, .. });
    let item = tree.add(strip, 3, kgpui::Style { basis: 200, .. });
    tree.interact(item, true, true);
    tree.layout(kgpui::Rect { 0, 0, 100, 100 });
    assert(tree.pan_at(50, 50, 0, 20) && tree.nodes[root].offset == 20 && tree.nodes[strip].offset == 0);
    assert(tree.pan_at(50, 50, 25, 0) && tree.nodes[root].offset == 20 && tree.nodes[strip].offset == 25);
    assert(tree.pan_at(50, 50, -10, 0) && tree.nodes[strip].offset == 15);
}
