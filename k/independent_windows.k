import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.windows;
import kui from "./kui";
import gallery;
import gfx;
import os;
import std;

fn update(surface: windows::Surface&, app: kgpui::App<gallery::Model>&, tree: kgpui::Tree&, scene: kgpui::Scene&, smoke: bool) {
    let keys = [kgpui::Binding { 100, gfx::scancode("R"), 0, 3 }];
    if !surface.begin_frame(app, tree, keys) { return; }
    let now = clock_ns() / 1000000;
    if surface.actions.len > 0 {
        var model = app.globals;
        for action in surface.actions { gallery::apply(model, action, now, true); }
        app.set_global(model);
    }
    let dirty = app.take_frame(surface.owner);
    if dirty {
        let state = app.entries[surface.owner.slot].value.input;
        gallery::paint(tree, state, app.globals, scene, now, true);
    }
    if !surface.finish_frame(app, scene, dirty) {
        surface.close(app);
        assert(!smoke);
    }
}

fn main() {
    let latin, ok = kgpui::truetype(embed_file("../apps/story/assets/LatinMedium.ttf"));
    let fallback, valid = kgpui::truetype(embed_file("../apps/story/assets/FiraCode-Regular.ttf"));
    assert(ok && valid);
    let faces = [latin, fallback];
    if windows::serve(desktop::Fonts { faces: faces, revision: 1, scale: 2, .. }) { return; }
    let argv = args();
    let smoke = argv.len == 2 && argv[1] == "--smoke";
    var app = kgpui::App<gallery::Model> { .. };
    var first = windows::Surface { .. };
    var second = windows::Surface { .. };
    var a = kgpui::Tree { .. };
    var b = kgpui::Tree { .. };
    gallery::build(a);
    gallery::build(b);
    var scene = kgpui::Scene { .. };
    assert(first.open(app, 100, "KUI / First", 360, 360, smoke));
    defer first.close(app);
    assert(second.open(app, 100, "KUI / Second", 400, 380, smoke));
    defer second.close(app);
    var step = 0;
    while first.process > 0 || second.process > 0 {
        first.update(app, a, scene, smoke);
        second.update(app, b, scene, smoke);
        if smoke {
            if step == 0 {
                assert(first.inject_click(80, 60));
            } else if step == 1 {
                assert(app.globals.count == 1 && second.actions.len == 0);
                let r = b.nodes[2].bounds;
                assert(second.inject_click(r.x + 8, r.y + 8));
            } else if step == 2 {
                assert(app.globals.mode.checked);
            } else if step == 3 {
                var left:  u8[>..] = [];
                var right: u8[>..] = [];
                assert(first.read_pixels(left) && second.read_pixels(right));
                assert(left[4 * 20] < 64 && right[4 * 20] < 64);
                assert(first.request_close());
            } else if step == 4 {
                assert(first.process == 0 && second.inject_key("R"));
            } else {
                assert(app.globals.count == 0 && app.globals.mode.checked);
                assert(second.process > 0 && second.actions.len == 1);
                print("KUI native windows shared counter, theme, close and shortcut passed");
                break;
            }
            step++;
        } else { sleep_ms(5); }
    }
    if smoke { assert(step == 5); }
}
