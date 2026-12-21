import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.desktop;
import kui from "./kui";
import reveal_demo;
import font;
import shaping from "./hosts/shaping";
import gfx;
import ui;
import os;
import std;

fn main() {
    let argv = args();
    let smoke = argv.len == 2 && argv[1] == "--smoke";
    assert(if smoke { gfx::open_headless(352, 232) } else { gfx::open("KUI / ImageReveal", 352, 232, 0) });
    defer gfx::close();
    let ctx = font::create();
    assert(ctx.id != 0);
    defer ui::destroy(ctx);
    var labels = shaping::Labels { font: shaping::make_font(font::data(), 14), .. };
    defer labels.dispose_labels();
    var images = desktop::Images { .. };
    defer { images.evict(true); }
    var s = kui::ImageReveal { .. };
    var job = reveal_demo::Job { .. };
    var scene = kgpui::Scene { .. };
    var frame = 0;
    var start = clock_ns();
    var attempt = 1;
    var retry = kgpui::Rect { .. };
    var last = -1;
    var first: u8[>..<] = [];
    while gfx::frame() {
        if gfx::key_pressed("Escape") { break; }
        ui::input_from_gfx(ctx);
        var activate = gfx::key_pressed("Return") || (smoke && frame == 3);
        for event in gfx::events() {
            if event.kind == gfx::EVENT_MOUSE_BUTTON && event.button == gfx::MOUSE_LEFT && event.down &&
                kgpui::inside(retry, event.x, event.y) { activate = true; }
        }
        if activate && s.reveal_error() { attempt++; start = clock_ns(); last = -1; }
        let times = [0, 480, 1000, 0, 900, 2100];
        let time = if smoke { times[frame] } else { min((clock_ns() - start) / 1000000, if attempt == 1 { 1500 } else { 2100 }) };
        if time != last {
            retry = reveal_demo::paint_job(job, s, scene, attempt, time, false);
            assert(labels.prepare_labels(ctx, scene, 100));
            last = time;
        }
        desktop::present(ctx, scene, reveal_demo::viewport, images);
        if smoke {
            let pixels = gfx::read_pixels(gfx::screen());
            if frame == 0 { first.append(pixels); }
            if frame == 2 { assert(s.reveal_error() && kgpui::inside(retry, 176, 128)); }
            if frame == 3 { assert(attempt == 2 && !s.reveal_error() && pixels == first); }
            if frame == 5 {
                assert(s.target == 1 && !s.reveal_error());
                var changed = 0;
                for y in 30..150 {
                    for x in 40..300 {
                        let i = 4 * (y * 352 + x);
                        if pixels[i] != first[i] { changed++; }
                    }
                }
                assert(changed > 10000);
                print("ImageReveal native retry, stale result rejection and completion passed");
                break;
            }
            frame++;
        }
    }
    if smoke { assert(frame == 5); }
}
