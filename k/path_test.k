import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
fn main() {
    var path = kgpui::PathBuilder { .. };
    let origin = kgpui::Point { 0, 0 };
    assert(!path.line_to(origin) && path.move_to(origin));
    let b = kgpui::Point { 0, 100 };
    let c = kgpui::Point { 100, 100 };
    let end = kgpui::Point { 100, 0 };
    assert(path.cubic_to(b, c, end));
    for i in 1001 {
        let t = i / 1000.0;
        let p = kgpui::Point { 100 * t * t * (3 - 2 * t), 300 * t * (1 - t) };
        var found = false;
        for j in 1..path.vertices.len {
            if kgpui::near_segment(p, path.vertices[j - 1], path.vertices[j], 0.251) { found = true; break; }
        }
        assert(found);
    }
    assert(path.close_path() && path.move_to(origin));
    assert(path.cubic_to(b, c, origin) && path.vertices.len > 2);
    let count = path.vertices.len;
    assert(!path.cubic_to(b, c, end, 0.000000000001) && count == path.vertices.len);
    assert(path.quadratic_to(b, end));
    var mask = kgpui::StrokeMask { .. };
    assert(mask.reset(3, 3));
    let segment = [kgpui::Point { 0, 1 }, kgpui::Point { 3, 1 }];
    for i in 2 { assert(mask.stroke_mask(segment, 1)); }
    mask.tint(kgpui::gray(75));
    assert(mask.rgba[3] == 128 && mask.rgba[15] == 128 && mask.rgba[27] == 0);
    var scene = kgpui::Scene { .. };
    let box = kgpui::Rect { 0, 0, 3, 3 };
    scene.path(box, box, kgpui::gray(10), segment, 1);
    assert(!scene.rasterize_strokes(0, box, kgpui::Rect { 1, 1, 3, 3 }, 1, 0));
    assert(scene.bytes.len == 0 && scene.commands.len == 1);
    assert(scene.rasterize_strokes(0, box, box, 1, 0, 2));
    assert(scene.bytes.len == 144);
    print("Adaptive path tessellation passed");
}
