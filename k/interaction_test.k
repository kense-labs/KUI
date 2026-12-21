import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";

fn main() {
    transfers();
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { .. });
    for id in [2, 3] {
        let index = tree.add(root, id, kgpui::Style { basis: 40, .. });
        tree.interact(index, true, true);
    }
    tree.layout(kgpui::Rect { 0, 0, 100, 80 });
    let a = kgpui::Key { 1, 2 };
    let b = kgpui::Key { 2, 2 };
    let c = kgpui::Key { 3, 0 };
    let single = [a];
    let double = [a, b];
    let other = [c];
    let bindings = [kgpui::Shortcut { 1, single, 10 }, kgpui::Shortcut { 1, double, 20 }, kgpui::Shortcut { 0, other, 30 }];
    var chord = kgpui::Chord { .. };
    assert(chord.stroke(tree, 2, a, bindings, 1, 1).pending);
    assert(chord.expire(tree, 2, 1.5) == 0);
    assert(chord.stroke(tree, 2, b, bindings, 1.5, 1).action == 20);
    assert(chord.expire(tree, 2, 3) == 0);
    assert(chord.stroke(tree, 2, a, bindings, 4, 1).pending);
    assert(chord.expire(tree, 2, 5) == 10 && chord.expire(tree, 2, 6) == 0);
    assert(chord.stroke(tree, 2, a, bindings, 7, 1).pending);
    assert(!chord.stroke(tree, 3, b, bindings, 7.1, 1).consumed);
    assert(chord.stroke(tree, 2, a, bindings, 8, 1).pending);
    assert(chord.stroke(tree, 2, c, bindings, 8.1, 1).action == 30);

    var s = kgpui::State { .. };
    var d = kgpui::Drag { .. };
    let press = kgpui::Input { x: 5, y: 5, down: true, .. };
    let release = kgpui::Input { x: 6, y: 5, up: true, .. };
    let down = d.gesture(s, tree.targets, press, 4);
    let click = d.gesture(s, tree.targets, release, 4);
    assert(match click { Click v => v.id == 2, _ => false });
    let again = d.gesture(s, tree.targets, press, 4);
    let start = d.gesture(s, tree.targets, kgpui::Input { x: 5, y: 10, .. }, 4);
    assert(match start { Start v => v.source == 2, _ => false });
    let move = d.gesture(s, tree.targets, kgpui::Input { x: 5, y: 50, .. }, 4);
    assert(match move { Move v => v.over == 3 && v.dy == 45, _ => false });
    let drop = d.gesture(s, tree.targets, kgpui::Input { x: 5, y: 50, up: true, .. }, 4);
    assert(match drop { Drop v => v.source == 2 && v.over == 3, _ => false });
    assert(s.capture == 0 && d.source == 0);
    let third = d.gesture(s, tree.targets, press, 4);
    let cancel = d.gesture(s, tree.targets, kgpui::Input { cancel: true, .. }, 4);
    assert(match cancel { Cancel v => v.source == 2, _ => false });
    print("Chord and drag tests passed");
}

fn transfers() {
    var app = kgpui::App<bool> { .. };
    var source = app.open_window(1);
    var dest = app.open_window(2);
    var transfer = kgpui::Transfer<i64> { .. };
    let bounds = kgpui::Rect { 0, 0, 20, 20 };
    var a = [kgpui::Target { 1, bounds, true, true }];
    var b = [kgpui::Target { 2, bounds, true, true }, kgpui::Target { 3, bounds, true, false }];
    for i in 1000 {
        assert(!transfer.begin_transfer(app, source, 1, i));
        app.entries[source.slot].value.input.capture = 1;
        assert(transfer.begin_transfer(app, source, 1, i));
        assert(transfer.hover_transfer(app, a, dest, b, 5, 5) == 0);
        assert(transfer.hover_transfer(app, a, dest, b[..1], 5, 5) == 2);
        if i % 5 == 0 {
            assert(app.close_window(dest));
            dest = app.open_window(2);
        }
        if i % 5 == 1 {
            assert(app.close_window(source));
            source = app.open_window(1);
        }
        a[0].enabled = i % 5 != 2;
        b[0].enabled = i % 5 != 3;
        let payload, received = transfer.finish_transfer(app, a, dest, b[..1], 5, 5);
        if i % 5 == 4 { assert(received && payload == i); } else { assert(!received); }
        let duplicate, ok = transfer.finish_transfer(app, a, dest, b[..1], 5, 5); assert(!transfer.active && !ok);
        a[0].enabled = true;
        b[0].enabled = true;
    }
    for i in 2 {
        app.entries[source.slot].value.input.capture = 1;
        assert(transfer.begin_transfer(app, source, 1, i));
        assert(transfer.hover_transfer(app, a, dest, b[..1], 5, 5) == 2);
        let hidden = if i == 0 { source } else { dest };
        assert(app.visibility(hidden, kgpui::WindowChange.Occlude));
        let ignored, ok = transfer.finish_transfer(app, a, dest, b[..1], 5, 5);
        assert(!ok && !transfer.active);
        assert(app.visibility(hidden, kgpui::WindowChange.Expose));
    }
    print("Cross-window payload delivery, invalidation and slot reuse passed");
}
