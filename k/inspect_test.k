import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
fn main() {
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 100, kgpui::Style { scroll: true, .. });
    let a = tree.add(root, 1, kgpui::Style { basis: 80, .. });
    let b = tree.add(root, 2, kgpui::Style { basis: 80, .. });
    tree.interact(b, false, false);
    tree.layout(kgpui::Rect { 0, 0, 100, 100 });
    var trace: kgpui::Inspection[>..<] = [];
    let hit = tree.inspect_at(50, 99) { item => trace.push(item); };
    assert(hit == 2 && trace.len == 2 && trace[0].parent == 100 && trace[1].parent == 0);
    assert(!trace[0].enabled && trace[0].visible.h == 20 && trace[1].limit == 60);
    tree.set_offset(root, 50);
    assert(trace[0].visible.h == 20 && tree.nodes[b].bounds.y == 30);
    let outside = tree.inspect_at(50, 100) { item => assert(false); };
    assert(outside == 0);
    var p = kgpui::Profiler { .. };
    assert(p.stats().frames == 0);
    for i in 240 { p.record(kgpui::FrameSample { paint_ns: i + 1, repainted: i % 2 == 0, .. }); }
    let summary = p.stats();
    assert(summary.frames == 120 && summary.repaints == 60 && summary.mean_ns == 180 &&
        summary.p95_ns == 234 && summary.max_ns == 240);
    print("Inspector and rolling frame statistics passed");
}
