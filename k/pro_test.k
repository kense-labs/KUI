import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.browser;
import kui from "./kui";
import os;
import std;

fn main() {
    var mask = kgpui::StrokeMask { .. };
    let trace = args().len > 1;
    for icon in kui::pro_icons {
        assert(icon.pro_mask(mask, 48));
        mask.tint(kgpui::gray(0));
        var alpha: u8[>..<] = [];
        var sum = 0;
        for i in 48 * 48 {
            let a = mask.rgba[i * 4 + 3];
            alpha.push(a);
            sum += a;
        }
        assert(sum > 48 * 255 && sum < 48 * 48 * 255);
        if trace { print(browser::encode(alpha)); }
    }
    var scene = kgpui::Scene { .. };
    let bounds = kgpui::Rect { 0, 0, 20, 20 };
    var cache = kui::ProRaster { .. };
    for frame in 100 {
        assert(cache.paint_cached(kui::ProIcon.Globe, scene, bounds, bounds, kgpui::gray(100), 1, 2));
    }
    assert(cache.version == 1 && scene.commands.len == 100 && scene.bytes.len == 40 * 40 * 4);
    scene.reset();
    assert(cache.paint_cached(kui::ProIcon.Globe, scene, bounds, bounds, kgpui::gray(0), 1, 2));
    assert(cache.version == 2 && scene.bytes[0] == 0);
    scene.reset();
    assert(cache.paint_cached(kui::ProIcon.Download, scene, bounds, bounds, kgpui::gray(100), 1, 2));
    assert(cache.version == 3 && scene.bytes[0] == 100);
    assert(scene.commands.len == 1 && scene.bytes.len == 40 * 40 * 4);
    if !trace { print(kui::pro_icons.len, " Pro icon masks passed"); }
}
