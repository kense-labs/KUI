import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
fn main() {
    let image = kgpui::Asset { 1, 1, 60, 30 };
    let box = kgpui::Rect { 0, 0, 100, 100 };
    let small = image.fit_rect(box, kgpui::Fit.Contain);
    let large = image.fit_rect(box, kgpui::Fit.Cover);
    assert(small.y == 25 && small.h == 50 && small.w == 100);
    assert(large.x == -50 && large.w == 200 && large.h == 100);
    var scene = kgpui::Scene { .. };
    let shape = kgpui::Rect { 20, 20, 40, 40 };
    let shadow = kgpui::Shadow { 0, 1, 6, 2, 0.5, kgpui::gray(0) };
    assert(scene.shadow(box, shape, 1, 0, shadow));
    let size = 52;
    assert(scene.bytes.len == size * size * 4);
    assert(scene.bytes[3] == 0 && scene.bytes[4 * (26 * size + 26) + 3] == 128);
    for i in size * size {
        assert(scene.bytes[i * 4 + 3] == scene.bytes[(size * size - i - 1) * 4 + 3]);
    }
    assert(scene.shadow(box, shape, 1, 0, shadow) && scene.bytes.len == size * size * 4 && scene.commands.len == 2);
    print("Image fit and shadow passed");
}
