import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kui from "./kui";
import math;
fn main() {
    var scene = kgpui::Scene { .. };
    let box = kgpui::Rect { 0, 0, 24, 24 };
    let ink = kgpui::gray(0);
    for glyph in kui::glyphs {
        glyph.icon(scene, box, box, ink);
    }
    assert(scene.commands.len == kui::paths.len && scene.points.len == 41 * kui::paths.len);
    for p in scene.points { assert(is_finite(p.x) && is_finite(p.y)); }
    for i in kui::glyphs.len {
        scene.reset();
        let a = kui::glyphs[i];
        let b = kui::glyphs[(i + 1) % kui::glyphs.len];
        kui::draw_glyph(scene, box, box, ink, a, b, 0.25);
        let length = scene.points.len;
        kui::draw_glyph(scene, box, box, ink, b, a, 0.75);
        for j in length {
            let p = scene.points[j];
            let q = scene.points[length + j];
            assert(abs(p.x - q.x) < 0.00001 && abs(p.y - q.y) < 0.00001);
        }
    }
    print("Glyph geometry and reversible interpolation passed");
}
