import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.desktop;
import kui from "./kui";
import counter_demo;
import font;
import shaping from "./hosts/shaping";
import gfx;
import ui;
import os;
import std;

fn main() {
    let argv = args();
    let smoke = argv.len == 2 && argv[1] == "--smoke";
    assert(if smoke { gfx::open_headless(352, 112) } else { gfx::open("KUI / AnimatedCounter", 352, 112, 0) });
    defer gfx::close();
    let ctx = font::create();
    assert(ctx.id != 0);
    defer ui::destroy(ctx);
    var labels = shaping::Labels { font: shaping::make_font(font::data(), 14), .. };
    defer labels.dispose_labels();
    var images = desktop::Images { .. };
    defer { images.evict(true); }
    var line = shaping::Line { font: shaping::make_font(font::data(), 30), .. };
    defer line.dispose();
    var e = kgpui::Editor { .. };
    var t = kgpui::TextLayout { .. };
    var sizes: f32[5] = [0, 0, 0, 0, 0];
    let symbols = ["0", ",", ".", "−", "$"];
    for i in 5 {
        assert(e.load_text(symbols[i]) && line.measure(ctx, t, e, 42));
        sizes[i] = t.width;
    }
    let metrics = kui::CounterMetrics { sizes[0], sizes[1], sizes[2], sizes[3], sizes[4], 0, 120 };
    var c = kui::AnimatedCounter { value: 999.99, decimals: 2, animate_on_view: true, .. };
    c.label.append("Balance"); c.prefix.append("$");
    var scene = kgpui::Scene { .. };
    var frame = 0;
    let start = clock_ns();
    var index = 0;
    var previous: u8[>..<] = [];
    var dirty = true;
    while gfx::frame() {
        if gfx::key_pressed("Escape") { break; } ui::input_from_gfx(ctx);
        let times = [0, 1900, 2000, 2110, 2120, 4200];
        let now = if smoke { times[frame] } else { (clock_ns() - start) / 1000000 };
        if gfx::key_pressed("Return") || (smoke && (frame == 2 || frame == 4)) {
            index = (index + 1) % counter_demo::values.len;
            c.set_value(counter_demo::values[index], now);
            dirty = true;
        }
        if dirty {
            scene.reset();
            dirty = counter_demo::draw(c, scene, metrics, now, false);
            assert(labels.prepare_labels(ctx, scene, 100));
        }
        desktop::present(ctx, scene, counter_demo::viewport, images);
        if smoke {
            let pixels = gfx::read_pixels(gfx::screen());
            if frame == 1 || frame == 3 || frame == 5 { assert(pixels != previous); }
            previous.clear();
            previous.append(pixels);
            if frame == 5 { assert(!dirty && c.description() == "Balance: $−5.25"); break; }
            frame++;
        }
    }
    if smoke { assert(frame == 5); print("Native counter rollover and reversal passed"); }
}
