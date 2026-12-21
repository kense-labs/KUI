import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.desktop;
import kui from "./kui";
import gallery;
import gfx;
import os;
import std;

fn main() {
    let argv = args();
    let smoke = argv.len == 2 && argv[1] == "--smoke";
    var host = desktop::Host { .. };
    var images = desktop::Images { .. };
    assert(host.open("KUI / kgpui", 360, 360, smoke));
    defer host.close(images);
    var tree = kgpui::Tree { .. };
    gallery::build(tree);
    var scene = kgpui::Scene { .. };
    var semantics = kgpui::Semantics { .. };
    var model = gallery::Model { .. };
    let keys = [kgpui::Binding { 100, gfx::scancode("R"), 0, 3 }];
    let font, valid = kgpui::truetype(embed_file("../apps/story/assets/LatinMedium.ttf"));
    let fallback, loaded = kgpui::truetype(embed_file("../apps/story/assets/FiraCode-Regular.ttf"));
    assert(valid && loaded);
    let fonts = [font, fallback];
    if smoke {
        var layout = kgpui::LabelLayout { .. };
        assert(layout.layout_label(fonts, "A∕q̈̀A", 20));
        assert(layout.glyphs[0].face == 0 && layout.glyphs[1].face == 1);
        assert(layout.glyphs[2].face == 1 && layout.glyphs[4].y < layout.glyphs[3].y);
        assert(layout.glyphs[5].face == 0 && layout.stops.len == 5);
    }
    var frame = 0;
    while host.begin_frame(tree, keys) {
        if gfx::key_pressed("Escape") { break; }
        let seconds = if smoke { frame * 0.2 } else { gfx::time() };
        let now = (seconds * 1000) as! i64;
        for action in host.actions { gallery::apply(model, action, now, smoke); }
        let held = gfx::key_down("Space") || gfx::key_down("Return");
        gallery::mode.feedback(model.mode, host.state, held, now, smoke);
        gallery::paint(tree, host.state, model, scene, now, smoke);
        if smoke {
            let sample = kgpui::Rect { 140, 324, 80, 32 };
            scene.label(sample, sample, kgpui::gray(255), "A∕A", 20);
        }
        semantics.begin_semantics(host.state.focus);
        let root = kgpui::SemanticNode { id: 100, parent: -1, role: kgpui::Role.Window, bounds: host.viewport, enabled: true, .. };
        if host.viewport.w > 0 && host.viewport.h > 0 {
            assert(semantics.add_semantic(root, "KUI") == 0 && semantics.scene_buttons(scene, 0));
        }
        let typography = desktop::Fonts { faces: fonts, revision: 1, scale: 2, .. };
        assert(host.finish_frame(scene, images, seconds, typography));
        if smoke {
            assert(semantics.nodes.len == 6 && images.glyphs.fallbacks == 0 && images.glyphs.spills == 0);
            if frame == 0 { assert(images.glyphs.uploads > 0); }
            else { assert(images.glyphs.hits > 0); }
            if frame == 2 { assert(images.glyphs.uploads == 0); }
            if frame == 0 {
                assert(semantics.semantic_hit(80, 60).id == 1);
                gfx::inject_mouse(80, 60, gfx::MOUSE_LEFT, true);
                gfx::inject_mouse(80, 60, gfx::MOUSE_LEFT, false);
            } else if frame == 1 {
                assert(host.cursor.applied == gfx::CURSOR_POINTER);
                assert(model.count == 1);
                let r = tree.nodes[2].bounds;
                gfx::inject_mouse(r.x + 8, r.y + 8, gfx::MOUSE_LEFT, true);
                gfx::inject_mouse(r.x + 8, r.y + 8, gfx::MOUSE_LEFT, false);
            } else if frame == 2 {
                assert(model.mode.checked && semantics.nodes[2].checked == 1);
                assert(gfx::inject_key("R", true) && gfx::inject_key("R", false));
            } else {
                let pixels = gfx::read_pixels(gfx::screen());
                assert(model.count == 0 && model.mode.checked && pixels.len == 360 * 360 * 4 && pixels[4 * (20 * 360 + 20)] < 64);
                // Sample the first button interior, away from its border.
                var ink = 0;
                for y in 44..70 {
                    for x in 130..230 {
                        if pixels[4 * (y * 360 + x)] < 128 { ink++; }
                    }
                }
                assert(ink > 30 && ink < 500);
                // Only the fallback division slash covers these center columns.
                var slash = 0;
                for y in 324..356 {
                    for x in 176..184 {
                        if pixels[4 * (y * 360 + x)] > 128 { slash++; }
                    }
                }
                assert(slash >= 4 && slash < 80);
                break;
            }
        }
        frame++;
    }
    if smoke { assert(frame == 3); print("Independent kgpui desktop gallery passed"); }
}
