import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
fn main() {
    var e = kgpui::Editor { .. };
    var t = kgpui::TextLayout { .. };
    assert(e.load_text("ab👩‍💻c\r\n\nx\n"));
    let ok = t.typeset(e, 20, 18) { cluster => if cluster.len > 1 { 20.0 } else { 10.0 } };
    assert(ok && t.lines.len == 6 && t.width == 20);
    let a = t.hit_text(22, 0);
    let b = t.hit_text(-1, 19);
    assert(a.index == 2 && b.index == 2 && a.upstream && !b.upstream);
    assert(t.caret_rect(a).x == 20 && t.caret_rect(b).x == 0);
    for i in e.boundaries.len {
        let r = t.caret_rect(kgpui::Caret { i, false });
        assert(t.hit_text(r.x, r.y).index == i);
    }
    var scene = kgpui::Scene { .. };
    let origin = kgpui::Point { 0, 0 };
    let mask = kgpui::Rect { 0, 0, 100, 36 };
    let ink = kgpui::gray(0);
    let highlight = kgpui::gray(200);
    assert(e.select_range(3, 1));
    assert(t.paint_text(e, scene, origin, mask, ink, highlight, true));
    assert(scene.commands.len == 4 && scene.commands[0].rect.w == 10 && scene.commands[2].rect.w == 20);
    assert(e.insert_text("") && !t.paint_text(e, scene, origin, mask, ink, highlight, true));
    print("Text measurement, selection and hit testing passed");
}
