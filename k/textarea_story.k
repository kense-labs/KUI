import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.desktop;
import shaping from "./hosts/shaping";
import sdl from "./hosts/sdl";
import kui from "./kui";
import gfx;
import ui;
import font;
import std;
import os;

extern fn inject_key(id: u32, key: i32) -> bool = "kg_test_key";
extern fn inject_ime(id: u32, commit: bool) -> bool = "kg_test_ime";
extern fn inject_button(id: u32, x: f32, y: f32, down: bool) -> bool = "kg_window_button";
let viewport = kgpui::Rect { 0, 0, 400, 360 };
fn main() {
    let argv = args();
    let smoke = argv.len == 2 && argv[1] == "--smoke";
    assert(gfx::open_headless(400, 360));
    defer gfx::close();
    assert(gfx::frame());
    let ctx = font::create();
    assert(ctx.id != 0);
    defer ui::destroy(ctx);
    var labels = shaping::Labels { font: shaping::make_font(font::data(), 14), .. };
    defer labels.dispose_labels();
    var app = kgpui::App<bool> { .. };
    defer app.shutdown();
    var window = sdl::open(app, 1, "KUI / Textarea", 400, 360, smoke);
    assert(window.id != 0);
    defer window.close(app);
    var a = kui::textarea(24, 56, 352);
    a.focused = true;
    assert(sdl::text_input(window.id, true));
    var e = kgpui::Editor { .. };
    var display = kgpui::Editor { .. };
    var layout = kgpui::TextLayout { .. };
    var preview = kgpui::TextLayout { .. };
    var scene = kgpui::Scene { .. };
    var images = desktop::Images { .. };
    defer { images.evict(true); }
    e.set_direction(kgpui::Direction.Auto);
    assert(e.load_text("Ready for review."));
    assert(e.select_range(17, 17));
    let theme = kui::theme(false);
    let box = a.text_box();
    var frame = 0;
    loop {
        var wait: i32 = if frame == 0 || smoke { 0 } else { -1 };
        var event = sdl::Event { .. };
        var text: u8[>..] = [];
        var reveal = false;
        loop {
            text.clear();
            if !sdl::poll(event, text, wait) { break; }
            wait = 0;
            if event.kind == sdl::QUIT { return; }
            if event.id != window.id { continue; }
            if event.kind == sdl::CLOSE || (event.kind == sdl::KEY_DOWN && event.key == gfx::scancode("Escape") && !e.composing) { return; }
            if window.visibility_event(app, event) {
                if event.obscures() { a.dragging = false; a.resizing = false; e.cancel_composition(); }
                continue;
            }
            if !app.drawable_window(window.owner) { continue; }
            if layout.revision != e.revision { assert(labels.measure_rows(ctx, layout, e, box.w, 20)); }
            let shift = (event.mods & gfx::MOD_SHIFT) != 0;
            if event.kind == sdl::WHEEL { a.scroll_area(layout, -event.y * 36); continue; }
            if event.kind == sdl::BLUR { a.dragging = false; a.resizing = false; e.cancel_composition(); continue; }
            if event.kind >= sdl::MOVE && event.kind <= sdl::UP {
                let hit = a.point_area(e, layout, kgpui::Input { x: event.x, y: event.y, down: event.kind == sdl::DOWN, up: event.kind == sdl::UP, reverse: shift, .. }, viewport.h);
                if event.kind == sdl::DOWN { let enabled = sdl::text_input(window.id, a.focused); }
                continue;
            }
            if !a.focused || a.disabled { continue; }
            if event.kind == sdl::KEY_DOWN && !e.composing {
                let key = event.key;
                if key == gfx::scancode("Up") || key == gfx::scancode("Down") {
                    reveal = layout.move_row(e, if key == gfx::scancode("Up") { -1 } else { 1 }, shift, a.preferred);
                    continue;
                }
                a.preferred = -1;
                if desktop::visual_key(layout, e, key, event.mods) { reveal = true; continue; }
            }
            if window.edit_event(e, event, text, true) { a.preferred = -1; reveal = true; }
        }
        if layout.revision != e.revision { assert(labels.measure_rows(ctx, layout, e, box.w, 20)); }
        if !app.drawable_window(window.owner) { continue; }
        ui::input_from_gfx(ctx);
        scene.reset();
        scene.draw(viewport, viewport, theme.surface, kgpui::Paint.Fill { 0 });
        scene.label(viewport, kgpui::Rect { 24, 26, 84, 20 }, theme.foreground, "Project note");
        var caret = kgpui::Rect { .. };
        if e.composing && e.preview(display) {
            assert(labels.measure_rows(ctx, preview, display, box.w, 20));
            a.reveal_area(display, preview);
            assert(a.paint_area(display, preview, scene, viewport, theme));
            let origin = kgpui::Point { box.x, box.y - a.scroll };
            assert(preview.underline_marked_text(display, e.marked_text_range(), scene, origin, box, theme.foreground));
            caret = preview.caret_rect(kgpui::Caret { display.selection.cursor, false });
        } else {
            if reveal { a.reveal_area(e, layout); }
            assert(a.paint_area(e, layout, scene, viewport, theme));
            caret = layout.caret_rect(kgpui::Caret { e.selection.cursor, e.upstream });
        }
        if a.focused { assert(sdl::input_area(window.id, 36, (box.y + caret.y - a.scroll) as! i32, 328, 20, caret.x as! i32)); }
        assert(labels.prepare_labels(ctx, scene, 10000));
        desktop::present(ctx, scene, viewport, images);
        let pixels = gfx::read_pixels(gfx::screen());
        assert(sdl::present_surface(window.id, pixels, 400, 360));
        frame++;
        if !smoke { continue; }
        if frame == 1 { assert(inject_key(window.id, gfx::scancode("Return") as i32) && inject_ime(window.id, false)); }
        if frame == 2 {
            assert(e.composing && preview.lines.len == 2 && caret.y == 20 && caret.x > 15);
            assert(inject_ime(window.id, true));
        }
        if frame == 3 {
            assert(e.text == "Ready for review.\n中文" && layout.lines.len == 2);
            var ink = 0;
            for y in 86..106 { for x in 36..62 { if pixels[4 * (y * 400 + x)] < 160 { ink++; } } }
            if labels.font != 0 { assert(ink > 20); }
            assert(inject_key(window.id, gfx::scancode("Up") as i32));
            assert(inject_button(window.id, 370, 162, true) && inject_button(window.id, 370, 222, false));
        }
        if frame == 4 {
            assert(a.bounds.h == 170 && caret.y == 0 && e.undo() && e.text == "Ready for review.\n");
            print("SDL Textarea newline, composition, rendered Chinese, navigation, resize and undo passed");
            break;
        }
    }
}
