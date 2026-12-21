import font;
import kui from "./kui";
import std;
import os;
import math;
import gfx;
import ui;
import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.desktop;
import kgpui.browser;

fn motion() {
    for damping in [0.0, 8.0, 20.0, 20.000001, 30.0, 2000.0] {
        let config = kgpui::Spring { 100, damping, 1 };
        var single = kgpui::Motion { 1, -3 };
        assert(config.advance(single, 10, 1));
        for fps in [24, 60, 144] {
            var split = kgpui::Motion { 1, -3 };
            for i in fps { assert(config.advance(split, 10, 1.0 / fps)); }
            assert(abs(single.position - split.position) < 0.00001);
            assert(abs(single.velocity - split.velocity) < 0.00001);
        }
        assert(config.advance(single, 0, 0.01, true) && single.position == 0 && single.velocity == 0);
    }
    var m = kgpui::Motion { 5, 0 };
    assert(!kgpui::Spring { 1, 1, 0 }.advance(m, 10, 1) && m.position == 5);
    assert(kgpui::Spring { 1, 0, 1 }.advance(m, 0, PI / 2));
    assert(abs(m.position) < 0.000001 && abs(m.velocity + 5) < 0.000001);
}

fn main() {
    motion();
    assert(gfx::open_headless(160, 160));
    defer gfx::close();
    let ctx = font::create();
    assert(ctx.id != 0);
    defer ui::destroy(ctx);
    var images = desktop::Images { .. };
    defer { images.evict(true); }
    var scene = kgpui::Scene { .. };
    let full = kgpui::Rect { 0, 0, 160, 160 };
    let black = kgpui::gray(0);
    let white = kgpui::gray(255);
    scene.draw(full, full, white, kgpui::Paint.Fill { 0 });
    scene.draw(full, kgpui::Rect { 20, 20, 120, 40 }, black, kgpui::Paint.Gradient { white, false });
    scene.draw(kgpui::Rect { 60, 80, 30, 40 }, kgpui::Rect { 20, 80, 120, 40 }, black, kgpui::Paint.Ellipse);
    scene.path(full, kgpui::Rect { 100, 100, 40, 40 }, black,
        [kgpui::Point { 0, -15 }, kgpui::Point { 15, 15 }, kgpui::Point { -15, 15 }], 0);
    scene.draw(full, kgpui::Rect { 10, 80, 30, 60 }, kgpui::Color { 240, 20, 40 }, kgpui::Paint.Gradient { kgpui::Color { 0, 10, 230 }, true });
    scene.draw(full, kgpui::Rect { 105, 70, 40, 25 }, kgpui::Color { 20, 160, 80 }, kgpui::Paint.Fill { 6 });
    let rgba: u8[16] = [255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 255, 255, 0, 255];
    assert(!scene.image_rgba(full, full, 1, 0, 3, 2, rgba));
    assert(scene.image_rgba(full, kgpui::Rect { 60, 130, 24, 24 }, 1, 0, 2, 2, rgba));
    assert(!scene.image_rgba(full, full, 1, 1, 2, 2, rgba));
    assert(scene.image_rgba(full, kgpui::Rect { 82, 130, 24, 24 }, 1, 0, 2, 2, rgba));
    assert(scene.bytes.len == 16);
    var text = kgpui::Editor { .. };
    var layout = kgpui::TextLayout { .. };
    assert(text.load_text("Hi") && desktop::measure_text(ctx, layout, text, 35, 20));
    assert(layout.width > 0 && layout.lines.len == 1 && text.select_range(0, 2));
    assert(layout.paint_text(text, scene, kgpui::Point { 113, 132 }, full, black, kgpui::gray(205), true));
    var curve = kgpui::PathBuilder { .. };
    assert(curve.move_to(kgpui::Point { -16, 0 }));
    assert(curve.cubic_to(kgpui::Point { -10, -10 }, kgpui::Point { 10, 10 }, kgpui::Point { 16, 0 }));
    let layer = scene.commands.len;
    scene.path(full, kgpui::Rect { 60, 0, 40, 20 }, black, curve.vertices, 1.5);
    kui::Glyph.Check.icon(scene, full, kgpui::Rect { 20, 0, 18, 18 }, black);
    assert(scene.rasterize_strokes(layer, kgpui::Rect { 20, 0, 80, 20 }, full, 2, 0));
    assert(scene.shadow(full, kgpui::Rect { 8, 28, 6, 24 }, 3, 0, kgpui::Shadow { 0, 1, 2, 1, 0.5, black }));
    var anchors = kgpui::Tree { .. };
    let root = anchors.add(-1, 1, kgpui::Style { .. });
    let strip = anchors.add(root, 2, kgpui::Style {
        rtl:      true,
        offsets:  kgpui::Insets { right: kgpui::px(8), top: kgpui::px(0), .. },
        position: kgpui::absolute(kgpui::px(44), kgpui::px(20)),
        flow: kgpui::Flow.Grid { 2, 20 }, gap: 4, .. });
    let a = anchors.add(strip, 3, kgpui::Style {
        abs_col_end: -1, col_start: 2,
        offsets:     kgpui::Insets { kgpui::px(0), kgpui::px(0), kgpui::px(0), kgpui::px(0) },
        position: kgpui::absolute(), .. });
    let b = anchors.add(strip, 4, kgpui::Style { .. });
    anchors.layout(full);
    assert(anchors.nodes[a].bounds.x == 108 && anchors.nodes[a].bounds.w == 20);
    assert(anchors.nodes[b].bounds.x == 132 && anchors.nodes[b].bounds.w == 20);
    var brand = kui::BrandRaster { .. };
    assert(brand.paint_brand(scene, "Gemini", false, full, anchors.nodes[a].bounds, 4));
    assert(brand.paint_brand(scene, "Kense", false, full, anchors.nodes[b].bounds, 5));
    let asset = images.load_asset(9, 0, "../apps/story/src/family_story/forms/sample-0.png");
    assert(asset.width == 96 && asset.height == 96);
    assert(images.load_asset(9, 0, "").width == 96);
    assert(scene.image_asset(full, kgpui::Rect { 140, 30, 20, 20 }, asset, kgpui::Fit.Native));
    assert(gfx::frame());
    ui::input_from_gfx(ctx);
    desktop::present(ctx, scene, full, images);
    let pixels = gfx::read_pixels(gfx::screen());
    assert(pixels[4 * (40 * 160 + 30)] < 50 && pixels[4 * (40 * 160 + 130)] > 200);
    assert(pixels[4 * (100 * 160 + 55)] == 255 && pixels[4 * (100 * 160 + 65)] == 0);
    assert(pixels[4 * (120 * 160 + 120)] == 0 && pixels[4 * (120 * 160 + 101)] == 255);
    let original = images.retain(1, 0, 2, 2, rgba);
    assert(original.id != 0 && images.entries.count == 5);
    assert(images.retain(1, 0, 2, 2, rgba).id == original.id);
    assert(images.retain(1, 1, 2, 2, rgba).id != original.id);
    images.frame++;
    images.evict();
    assert(images.entries.count == 0);
    assert(images.unload_asset(9) && !images.unload_asset(9));
    let argv = args();
    if argv.len == 2 {
        assert(gfx::screenshot(argv[1]));
        browser::present(scene);
    } else { print("Spring, gradient, clipping and path tests passed"); }
}
