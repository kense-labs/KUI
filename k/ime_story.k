import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.desktop;
import kui from "./kui";
import sdl from "./hosts/sdl";
import gfx;
import ui;
import font;
import shaping from "./hosts/shaping";
import os;
import std;
extern fn inject_drop(id: u32, files: bool, x: f32, y: f32) -> bool = "kg_test_drop";
extern fn inject_ime(id: u32, commit: bool) -> bool = "kg_test_ime";

fn paint(line: shaping::Line&, ctx: ui::Context, scene: kgpui::Scene&, f: kui::Field&, e: kgpui::Editor&, layout: kgpui::TextLayout&, area: kgpui::Rect) -> i32 {
    assert(line.measure(ctx, layout, e, 20));
    assert(f.paint_field(e, layout, scene, area, kui::theme(false), true));
    let offset = e.utf16_offset(e.selection.cursor);
    let caret, valid = layout.bounds_for_range(e, kgpui::Utf16Range { offset, offset }, kgpui::Point { .. });
    assert(valid);
    (caret.x - f.offset) as! i32
}

fn main() {
    let argv = args();
    let smoke = argv.len == 2 && argv[1] == "--smoke";
    assert(gfx::open_headless(360, 112));
    defer gfx::close();
    assert(gfx::frame());
    let ctx = font::create();
    assert(ctx.id != 0);
    defer ui::destroy(ctx);
    var line = shaping::Line { font: shaping::make_font(font::data(), 14), .. };
    defer line.dispose();
    var app = kgpui::App<bool> { .. };
    defer app.shutdown();
    var window = sdl::open(app, 1, "KUI / Composition", 360, 112, smoke);
    assert(window.id != 0);
    defer window.close(app);
    assert(sdl::text_input(window.id, true));
    defer { let stopped = sdl::text_input(window.id, false); }
    var e = kgpui::Editor { .. };
    e.set_direction(kgpui::Direction.Auto);
    assert(e.load_text(""));
    var display = kgpui::Editor { .. };
    var layout = kgpui::TextLayout { .. };
    var scene = kgpui::Scene { .. };
    var images = desktop::Images { .. };
    defer { images.evict(true); }
    var f = kui::Field { bounds: kgpui::Rect { 24, 34, 312, 44 }, focused: true, .. };
    let area = kgpui::Rect { 0, 0, 360, 112 };
    var touchTree = kgpui::Tree { .. };
    let field = touchTree.add(-1, 1, kgpui::Style { .. });
    touchTree.interact(field, true, true);
    touchTree.layout(f.bounds);
    var fingers = kgpui::Touches { .. };
    var frame = 0;
    var batch = sdl::Drops { .. };
    var received = 0;
    loop {
        var event = sdl::Event { .. };
        var text: u8[>..] = [];
        var wait: i32     = if smoke || frame == 0 { 0 } else { -1 };
        var dirty = frame == 0;
        loop {
            text.clear();
            if !sdl::poll(event, text, wait) { break; }
            wait = 0;
            if event.kind == sdl::QUIT || event.kind == sdl::CLOSE || (event.kind == sdl::KEY_DOWN && event.key == gfx::scancode("Escape") && !e.composing) {
                assert(!smoke);
                return;
            }
            if event.id != window.id { continue; }
            if window.visibility_event(app, event) {
                if event.obscures() {
                    f.dragging = false; e.cancel_composition(); batch.active = false;
                    fingers.clear_touches(app.entries[window.owner.slot].value.input);
                }
                dirty = true; continue;
            }
            if !app.drawable_window(window.owner) { continue; }
            let touch = window.send_touch(app, touchTree, fingers, event);
            if !e.composing && touch.action == 1 {
                assert(line.measure(ctx, layout, e, 20));
                let located = f.locate(e, layout, kgpui::Input { x: event.x, y: event.y, down: true, up: true, .. });
                let enabled = sdl::text_input(window.id, f.focused);
            }
            if window.drop_event(app, batch, event, text) {
                received++;
                if batch.items.len == 1 && !batch.items[0].file {
                    assert(line.measure(ctx, layout, e, 20));
                    if f.drop_text(e, layout, batch.x, batch.y, batch.bytes) {
                        let enabled = sdl::text_input(window.id, true);
                    }
                } else if smoke {
                    assert(batch.items.len == 2 && batch.items[0].file && batch.items[1].file);
                    assert(batch.bytes[..batch.items[0].end] == "/tmp/K UI.png" && batch.bytes[batch.items[1].start..] == "/tmp/b.png");
                }
            }
            if !e.composing && event.kind >= sdl::MOVE && event.kind <= sdl::UP {
                assert(line.measure(ctx, layout, e, 20));
                let changed = f.locate(e, layout, kgpui::Input { x: event.x, y: event.y, down: event.kind == sdl::DOWN, up: event.kind == sdl::UP, .. });
                if event.kind == sdl::DOWN { let enabled = sdl::text_input(window.id, f.focused); }
            }
            if event.kind == sdl::BLUR { f.dragging = false; }
            if f.focused {
                if event.kind == sdl::KEY_DOWN && !e.composing {
                    assert(line.measure(ctx, layout, e, 20));
                    if desktop::visual_key(layout, e, event.key, event.mods) { dirty = true; continue; }
                }
                let edited = window.edit_event(e, event, text);
            }
            dirty = true;
        }
        if !app.drawable_window(window.owner) || (!dirty && !smoke) { continue; }
        ui::input_from_gfx(ctx);
        scene.reset();
        var cursor: i32 = 0;
        if e.composing && e.preview(display) {
            cursor = paint(line, ctx, scene, f, display, layout, area);
            let box = f.content_box();
            let origin = kgpui::Point { box.x - f.offset, box.y };
            assert(layout.underline_marked_text(display, e.marked_text_range(), scene, origin, box, kui::theme(false).foreground));
        } else { cursor = paint(line, ctx, scene, f, e, layout, area); }
        if f.focused { assert(sdl::input_area(window.id, 36, 46, 288, 20, cursor)); }
        assert(line.draw_labels(scene, 1));
        desktop::present(ctx, scene, area, images);
        let pixels = gfx::read_pixels(gfx::screen());
        assert(sdl::present_surface(window.id, pixels, 360, 112));
        frame++;
        if !smoke { continue; }
        if frame == 1 { assert(inject_ime(window.id, false)); }
        if frame == 2 {
            assert(e.composing && e.text.len == 0 && display.text == "zhong" && cursor > 15);
            assert(display.selection.anchor == 5 && display.selection.cursor == 5);
            assert(pixels[4 * (65 * 360 + 40)] < 240);
            assert(inject_ime(window.id, true));
        }
        if frame == 3 {
            assert(!e.composing && e.text == "中文" && e.undo() && e.text.len == 0);
            assert(e.redo());
            assert(inject_drop(window.id, true, 50, 50));
            assert(inject_drop(window.id, false, 10, 10));
            assert(inject_drop(window.id, false, 36, 50));
        }
        if frame == 4 {
            assert(received == 3 && e.text == str("KUI", "中文") && e.undo() && e.text == "中文");
            print("SDL composition, file batches, text drop and undo passed");
            break;
        }
    }
}
