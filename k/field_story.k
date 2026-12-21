import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.desktop;
import kui from "./kui";
import font;
import accessibility from "./hosts/accessibility";
import shaping from "./hosts/shaping";
import gfx;
import ui;
import os;
import std;

fn main() {
    let argv = args();
    let smoke = argv.len == 2 && argv[1] == "--smoke";
    assert(if smoke { gfx::open_headless(360, 112) } else { gfx::open("KUI / Input", 360, 112, 0) });
    defer gfx::close();
    let ax = accessibility::connect("KUI / Input", smoke);
    defer accessibility::disconnect(ax);
    let ctx = font::create();
    assert(ctx.id != 0);
    defer ui::destroy(ctx);
    var line = shaping::Line { font: shaping::make_font(font::data(), 14), .. };
    defer line.dispose();
    var images = desktop::Images { .. };
    defer { images.evict(true); }
    var e = kgpui::Editor { .. };
    e.set_direction(kgpui::Direction.Auto);
    assert(e.load_text(""));
    var t = kgpui::TextLayout { .. };
    var scene = kgpui::Scene { .. };
    var f = kui::Field { bounds: kgpui::Rect { 24, 34, 312, 44 }, .. };
    let viewport = kgpui::Rect { 0, 0, 360, 112 };
    let theme = kui::theme(false);
    var frame = 0;
    while gfx::frame() {
        if gfx::key_pressed("Escape") { break; }
        ui::input_from_gfx(ctx);
        if accessibility::receive(ax, 1, e) { f.focused = true; gfx::text_input(true); }
        for event in gfx::events() {
            if event.kind == gfx::EVENT_FOCUS_LOST || event.kind == gfx::EVENT_MOUSE_MOTION ||
               (event.kind == gfx::EVENT_MOUSE_BUTTON && event.button == gfx::MOUSE_LEFT) {
                if e.revision != t.revision { assert(line.measure(ctx, t, e, 20)); }
                let mouse = event.kind == gfx::EVENT_MOUSE_BUTTON;
                let before = f.focused;
                let changed = f.locate(e, t, kgpui::Input { x: event.x, y: event.y, down: mouse && event.down, up: mouse && !event.down,
                        reverse: (event.mods & gfx::MOD_SHIFT) != 0, cancel: event.kind == gfx::EVENT_FOCUS_LOST, .. });
                if f.focused != before { gfx::text_input(f.focused); }
            } else if event.kind == gfx::EVENT_KEY && event.down && event.scancode == gfx::scancode("Tab") {
                f.focused = true;
                gfx::text_input(true);
            } else if f.focused {
                if event.kind == gfx::EVENT_KEY && event.down {
                    if e.revision != t.revision { assert(line.measure(ctx, t, e, 20)); }
                    if desktop::visual_key(t, e, event.scancode, event.mods) { continue; }
                }
                let changed = desktop::edit(e, event, true);
            }
        }
        if e.revision != t.revision { assert(line.measure(ctx, t, e, 20)); }
        scene.reset();
        scene.draw(viewport, viewport, theme.surface, kgpui::Paint.Fill { 0 });
        assert(f.paint_field(e, t, scene, viewport, theme, true));
        assert(line.draw_labels(scene, 1));
        accessibility::field(ax, 1, "Input", e, f.focused, f.bounds);
        accessibility::publish_tree(ax);
        desktop::present(ctx, scene, viewport, images);
        if !smoke { continue; }
        frame++;
        if frame == 1 {
            gfx::inject_mouse(50, 55, gfx::MOUSE_LEFT, true);
            gfx::inject_mouse(50, 55, gfx::MOUSE_LEFT, false);
        }
        if frame == 2 { assert(f.focused && gfx::inject_text("Hello")); }
        if frame == 3 {
            assert(e.text == "Hello");
            let pixels = gfx::read_pixels(gfx::screen());
            var ink = 0;
            for y in 46..66 { for x in 36..65 { if pixels[4 * (y * 360 + x)] < 150 { ink++; } } }
            assert(ink > 10);
            gfx::inject_mouse(36, 55, gfx::MOUSE_LEFT, true);
            gfx::inject_mouse(150, 55, gfx::MOUSE_LEFT, false);
        }
        if frame == 4 { assert(e.selection.anchor == 0 && e.selection.cursor == 5 && gfx::inject_text("中文")); }
        if frame == 5 {
            assert(e.text == "中文" && e.selection.cursor == 2);
            if line.font != 0 {
                let pixels = gfx::read_pixels(gfx::screen());
                assert(t.visual.len == 2 && t.width > 20);
                for c in t.visual {
                    var dark = 0;
                    for y in 46..66 {
                        for x in ((37 + c.left) as! i64)..((35 + c.right) as! i64) {
                            if pixels[4 * (360 * y + x)] < 150 { dark++; }
                        }
                    }
                    assert(dark > 10);
                }
            }
            gfx::inject_mouse(5, 5, gfx::MOUSE_LEFT, true);
        }
        if frame == 6 { assert(!f.focused); break; }
    }
    if smoke { assert(frame == 6); print("Input story passed"); }
}
