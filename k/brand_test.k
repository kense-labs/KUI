import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.browser;
import kui from "./kui";
import std;
import os;
fn main() {
    var cache = kui::BrandRaster { .. };
    let trace = args().len > 1;
    for dark in [false, true] {
        for i in kui::brands.len {
            assert(cache.prepare_brand(i, dark, 48));
            assert(cache.rgba.len == cache.side * cache.side * 4);
            if trace { print(browser::encode(cache.rgba)); }
        }
    }
    var scene = kgpui::Scene { .. };
    let box = kgpui::Rect { 0, 0, 24, 24 };
    assert(cache.paint_brand(scene, "claude sonnet", false, box, box, 1, 2));
    let version = cache.version;
    assert(cache.paint_brand(scene, "Anthropic", true, box, box, 1, 2) && cache.version == version);
    assert(!cache.paint_brand(scene, "unknown", true, box, box, 2, 2));
    if !trace { print("28 brand marks in light and dark themes passed"); }
    assert(kui::brand_index("  gPt-5 ") == kui::brand_index("OpenAI") && kui::brand_index("OpenAI") > 0);
    assert(kui::brand_index("unsupported") == -1);
}
