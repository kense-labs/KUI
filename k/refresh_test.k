import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.desktop;
import gfx;
fn main() {
    assert(gfx::open_headless(240, 120));
    defer gfx::close();
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { .. });
    let a = tree.add(root, 2, kgpui::Style { basis: 60, .. });
    let b = tree.add(root, 3, kgpui::Style { basis: 60, .. });
    tree.interact(a, true, true);
    tree.interact(b, true, true);
    tree.layout(kgpui::Rect { 0, 0, 240, 120 });
    var state = kgpui::State { .. };
    var pointer = desktop::Pointer { .. };
    var actions: i64[>..<]            = [];
    var keys:    kgpui::Binding[>..<] = [];
    var paints = 0;
    for i in 100 {
        gfx::inject_mouse(i + 1, i + 1, 0, false);
        assert(gfx::frame());
        if desktop::collect(tree, state, pointer, actions, keys) { paints++; }
    }
    assert(paints == 2 && state.hover == 3);
    print("100 pointer updates, 2 scene invalidations passed");
}
