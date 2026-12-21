import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import std;
fn main() {
    invalid_paths();
    fills();
    var path = kgpui::SvgPath { .. };
    assert(path.svg_path("M2 3 4 5h2v-4z m1-1 l2-1"));
    assert(path.starts.len == 2 && path.points.len == 7);
    assert(path.points[6].x == 5 && path.points[6].y == 1);
    assert(path.svg_path("m.5,.5 c1e1 1 2 4 4 6 S12 10 14 8 q1 2 3 4 t4 -5"));
    assert(path.svg_path("M0 10 A10 10 0 0110 0"));
    let end = path.points[path.points.len - 1];
    assert(end.x == 10 && end.y == 0);
    for p in path.points { assert(abs((p.x - 10) * (p.x - 10) + (p.y - 10) * (p.y - 10) - 100) < 0.001); }
    print("SVG paths passed");
}

fn invalid_paths() {
    var path = kgpui::SvgPath { .. };
    for bad in ["", "  ", "M1 2", "L4 2", "M1 2H1,", "M1 2H1e-", "M2 3t4", "M1 1a5 5 0 2 0 2 3",
        "M1 2L3 4 M8 9 C1 2 3", "M2 3X0 0", "M0 0L3,,2", "M0 0V1e999", "M1 2z3 4"] {
        assert(!path.svg_path(bad));
        assert(path.starts.len == 0 && path.points.len == 0);
    }
    assert(path.svg_path("M0 0 A1 1 0 0 0 20 0"));
    for p in path.points { assert(abs((p.x - 10) * (p.x - 10) + p.y * p.y - 100) < 0.001 && p.y >= 0); }
    assert(path.svg_path("M0 0a0 2 45 1 1 2 3"));
    assert(path.points.len == 2 && path.points[1].x == 2 && path.points[1].y == 3);
    assert(path.svg_path("M2 1L4 4", 2, kgpui::Point { 3, 4 }));
    assert(path.points[0].x == 7 && path.points[1].y == 12);
    assert(path.apply_transform(kgpui::Affine { 0, 1, -1, 0, 16, 0 }));
    assert(path.points[0].x == 10 && path.points[0].y == 7 && path.points[1].x == 4 && path.points[1].y == 11);
}

fn fills() {
    var m = kgpui::StrokeMask { .. };
    var p = kgpui::SvgPath { .. };
    assert(p.svg_path("M-1 -1H6V6H-1z M1 1h3v3H1"));
    assert(m.reset(5, 5) && m.fill_svg(p));
    for value in m.bits { assert(value == 65535); }
    assert(m.reset(5, 5) && m.fill_svg(p, kgpui::FillRule.EvenOdd));
    for i in m.bits.len {
        let edge = i < 5 || i >= 20 || i % 5 == 0 || i % 5 == 4;
        assert(m.bits[i] == (if edge { 65535 } else { 0 }));
    }
    assert(p.svg_path("M0 0H5V5H0z M1 1v3h3V1z"));
    assert(m.reset(5, 5) && m.fill_svg(p));
    assert(m.bits[0] == 65535 && m.bits[12] == 0);
    // Independent point-in-polygon test for self-intersecting contours.
    var seed = 77;
    for iteration in 300 {
        p.points.clear();
        p.starts.clear();
        p.starts.push(0);
        for i in 9 {
            seed = seed * 48271 % 2147483647;
            let x = seed % 9 - 2;
            seed = seed * 48271 % 2147483647;
            p.points.push(kgpui::Point { x, seed % 9 - 2 });
        }
        for odd in [false, true] {
            assert(m.reset(5, 5) && m.fill_svg(p, if odd { kgpui::FillRule.EvenOdd } else { kgpui::FillRule.NonZero }));
            for y in 20 {
                for x in 20 {
                    let px = (2 * x + 1) / 8.0;
                    let py = (2 * y + 1) / 8.0;
                    var w = 0;
                    for j in 9 {
                        let a = p.points[j];
                        let b = p.points[(j + 1) % 9];
                        let side = (b.x - a.x) * (py - a.y) - (b.y - a.y) * (px - a.x);
                        if a.y <= py && b.y > py && side > 0 { w++; }
                        if a.y > py && b.y <= py && side < 0 { w--; }
                    }
                    let bit = (1 as u32) << ((y % 4) * 4 + x % 4);
                    assert(((m.bits[y / 4 * 5 + x / 4] & bit) != 0) == (if odd { (w & 1) != 0 } else { w != 0 }));
                }
            }
        }
    }
}
