import std;
import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kui from "./kui";

fn pointer() {
    var s = kgpui::State { .. };
    let a = kgpui::Target { 1, kgpui::Rect { 10, 10, 40, 40 }, true, true };
    let b = kgpui::Target { 2, kgpui::Rect { 50, 10, 40, 40 }, true, true };
    let down = kgpui::Input { x: 10, y: 10, down: true, .. };
    let release = kgpui::Input { x: 10, y: 10, up: true, .. };
    let click = kgpui::Input { x: 10, y: 10, down: true, up: true, .. };
    assert(kgpui::dispatch(s, [a, b], down) == 0 && s.capture == 1);
    assert(kgpui::dispatch(s, [b, a], release) == 1);
    assert(kgpui::dispatch(s, [a, b], release) == 0);
    assert(kgpui::dispatch(s, [a, b], down) == 0);
    assert(kgpui::dispatch(s, [a, b], kgpui::Input { x: 50, y: 10, up: true, .. }) == 0 && s.hover == 2);
    assert(kgpui::dispatch(s, [a], down) == 0);
    assert(kgpui::dispatch(s, [b], release) == 0 && s.focus == 0);
    assert(kgpui::dispatch(s, [a], down) == 0);
    assert(kgpui::dispatch(s, [a], kgpui::Input { cancel: true, .. }) == 0);
    assert(kgpui::dispatch(s, [a], release) == 0);
    var overlay = kgpui::Target { 3, a.bounds, false, false };
    assert(kgpui::dispatch(s, [a, overlay], click) == 0);
    overlay.enabled = true;
    assert(kgpui::dispatch(s, [a, overlay], click) == 3 && s.focus == 0);
}

fn buttons() {
    var s = kgpui::State { .. };
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 100, kgpui::Style { gap: 8, .. });
    let normal = kui::Button { 1, "Save", kui::Variant.Primary, kui::Size.Md, false, false };
    let disabled = kui::Button { 2, "Reset", kui::Variant.Danger, kui::Size.Sm, true, false };
    let loading = kui::Button { 3, "Wait", kui::Variant.Ghost, kui::Size.Lg, false, true };
    for button in [normal, disabled, loading] {
        let index = button.mount(tree, root);
        assert(index > 0);
    }
    let viewport = kgpui::Rect { 0, 0, 100, 154 };
    tree.layout(viewport);
    let targets = tree.targets[..];
    let b = targets[1];
    let c = targets[2];
    assert(b.bounds.y == 52 && c.bounds.y == 96 && c.bounds.h == 50);
    var row = kgpui::Tree { .. };
    let parent_row = row.add(-1, 100, kgpui::Style { flow: kgpui::Flow.Row, align: kgpui::Align.Center, .. });
    let child = normal.mount(row, parent_row, 42);
    row.layout(kgpui::Rect { 0, 0, 300, 60 });
    assert(row.nodes[child].bounds.w == 76 && row.nodes[child].bounds.h == 44);
    let tab = kgpui::Input { tab: true, .. };
    let back = kgpui::Input { tab: true, reverse: true, .. };
    let enter = kgpui::Input { activate: true, .. };
    assert(kgpui::dispatch(s, targets, back) == 0 && s.focus == 3);
    assert(kgpui::dispatch(s, targets, enter) == 0);
    assert(kgpui::dispatch(s, targets, tab) == 0 && s.focus == 1);
    assert(kgpui::dispatch(s, targets, enter) == 1);
    assert(kui::face(normal, kui::theme(false), s).outline);
    assert(kgpui::dispatch(s, targets, tab) == 0 && s.focus == 3);
    assert(kgpui::dispatch(s, targets, back) == 0 && s.focus == 1);
    assert(kgpui::dispatch(s, targets, kgpui::Input { y: 55, down: true, up: true, .. }) == 0);
    assert(kgpui::dispatch(s, targets, kgpui::Input { y: 100, down: true, up: true, .. }) == 0);
    assert(kgpui::dispatch(s, targets, kgpui::Input { down: true, .. }) == 0);
    var pending = normal;
    pending.loading = true;
    var next = kgpui::Tree { .. };
    let parent = next.add(-1, 100, kgpui::Style { .. });
    let index = pending.mount(next, parent);
    next.layout(viewport);
    let busy = next.targets[0];
    assert(kgpui::dispatch(s, [busy], kgpui::Input { up: true, .. }) == 0 && s.capture == 0);
    assert(kgpui::dispatch(s, [b], tab) == 0 && s.focus == 0);
    let empty: kgpui::Target[>..] = [];
    assert(kgpui::dispatch(s, empty, back) == 0);
}

fn main() {
    pointer();
    buttons();
    print("kgpui and KUI tests passed");
}
