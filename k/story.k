import font;
import accessibility from "./hosts/accessibility";
import shaping from "./hosts/shaping";
import os;
import std;
import gfx;
import ui;
import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.desktop;
import kui from "./kui";
import gallery;

fn main() {
    let argv = args();
    let smoke = argv.len == 2 && argv[1] == "--smoke";
    let reduced = argv.len == 2 && argv[1] == "--reduce-motion";
    let opened = if smoke { gfx::open_headless(360, 360) } else { gfx::open("KUI / Button", 360, 360, gfx::WINDOW_RESIZABLE) };
    if !opened { write_stderr(str(gfx::error(), "\n")); }
    assert(opened);
    defer gfx::close();
    let ax = accessibility::connect("KUI / Button", smoke);
    defer accessibility::disconnect(ax);
    let ctx = font::create();
    assert(ctx.id != 0);
    defer ui::destroy(ctx);
    var labels = shaping::Labels { font: shaping::make_font(font::data(), 14), .. };
    defer labels.dispose_labels();
    var app = kgpui::App<bool> { .. };
    let window = app.open_window(100);
    defer app.shutdown();
    var models = kgpui::Store<gallery::Model> { .. };
    defer models.dispose_store();
    let model = models.create(gallery::Model { .. });
    let view = app.attach(models, model, window);
    let subscription = models.observe(model, 100);
    var invalidated: i64[>..<] = [];
    var frame = 0;
    var spinner = [0; 324];
    var tree = kgpui::Tree { .. };
    gallery::build(tree);
    var pointer = desktop::Pointer { .. };
    var actions: i64[>..<] = [];
    var images = desktop::Images { .. };
    defer { images.evict(true); }
    var scene = kgpui::Scene { .. };
    let bindings = [kgpui::Binding { 100, gfx::scancode("R"), 0, 3 }];
    var profiling = smoke || (argv.len == 2 && argv[1] == "--inspect");
    var profiler = kgpui::Profiler { .. };
    var pulse = 0;
    var wakes = 0;
    while gfx::frame() {
        if gfx::key_pressed("Escape") { break; }
        ui::input_from_gfx(ctx);
        let size = gfx::screen_size();
        let viewport = kgpui::Rect { 0, 0, size.x, size.y };
        if viewport.w <= 0 || viewport.h <= 0 { continue; }
        if gfx::key_pressed("F2") { profiling = !profiling; }
        let begin = if profiling { clock_ns() } else { 0 };
        let previous = tree.nodes[0].bounds;
        let resized = previous.w != viewport.w || previous.h != viewport.h;
        if resized { tree.layout(viewport); }
        let laid_out = if profiling { clock_ns() } else { 0 };
        let input = desktop::collect(tree, app.entries[window.slot].value.input, pointer, actions, bindings);
        let state = app.entries[window.slot].value.input;
        let seconds = if smoke { frame * 0.2 } else { gfx::time() };
        let now = (seconds * 1000) as! i64;
        let press = accessibility::poll(ax); if press != 0 { actions.push(press); }
        for action in actions { let token = app.submit(window, action); }
        let steps = app.advance(now, 64) { work =>
            if work.serial > 0 { pulse = 0; wakes++; }
            else {
                let changed = app.publish(models, view) { data => gallery::apply(data, work.action, now, reduced); };
            }
            true
        };
        if input || resized {
            let held = gfx::key_down("Space") || gfx::key_down("Return");
            let updated = app.publish(models, view) { data => gallery::mode.feedback(data.mode, state, held, now, reduced); };
        }
        models.flush(invalidated);
        let data = models.read(model);
        guard data else { break; }
        if resized || invalidated.len > 0 || input { let requested = app.request_frame(window); }
        let updated_at = if profiling { clock_ns() } else { 0 };
        let repaint = app.take_frame(window);
        if repaint {
            gallery::paint(tree, state, data, scene, now, reduced);
            accessibility::update(ax, scene);
            assert(labels.prepare_labels(ctx, scene, 10000));
            gallery::animation(app, window, pulse, data.mode.animating(now, reduced), now);
        }
        let painted_at = if profiling { clock_ns() } else { 0 };
        desktop::present(ctx, scene, viewport, images, if reduced { 0.0 } else { seconds });
        if profiling {
            let elapsed = clock_ns() - painted_at;
            profiler.record(kgpui::FrameSample { laid_out - begin, updated_at - laid_out, painted_at - updated_at, elapsed,
                tree.order.len, tree.targets.len, scene.commands.len, scene.bytes.len, repaint });
            if !smoke && (gfx::events().len > 0 || resized) {
                let hit = tree.inspect_at(pointer.x, pointer.y) { item =>
                    let r = item.bounds;
                    let v = item.visible;
                    print("node ", item.id, " parent ", item.parent, " box ", r.x, ",", r.y, " ", r.w, "x", r.h,
                         " visible ", v.x, ",", v.y, " ", v.w, "x", v.h, " scroll ", item.offset, "/", item.limit);
                };
            }
            if profiler.count % 120 == 0 || (smoke && frame == 8) {
                let stats = profiler.stats();
                print("frames ", stats.frames, " repainted ", stats.repaints, " CPU mean/p95/max (us) ",
                    stats.mean_ns / 1000, "/", stats.p95_ns / 1000, "/", stats.max_ns / 1000, " commands ", scene.commands.len,
                    " scene bytes ", scene.bytes.len);
            }
        }
        frame++;
        if smoke {
            if frame <= 2 {
                let pixels = gfx::read_pixels(gfx::screen());
                var ink = 0;
                var changed = 0;
                for i in spinner.len {
                    let pixel = pixels[4 * ((293 + i / 18) * 360 + 171 + i % 18)];
                    if pixel < 190 { ink++; }
                    if pixel != spinner[i] { changed++; }
                    spinner[i] = pixel;
                }
                assert(ink > 5 && changed > 5);
            }
            if frame == 1 { gfx::inject_mouse(80, 60, gfx::MOUSE_LEFT, true); }
            if frame == 2 { gfx::inject_mouse(80, 60, gfx::MOUSE_LEFT, false); }
            if frame == 3 {
                assert(data.count == 1);
                let pixels = gfx::read_pixels(gfx::screen());
                assert(pixels[4 * (60 * 360 + 80)] < 64);
                assert(pixels[4 * (60 * 360 + 20)] == 255);
                assert(gfx::inject_key("Tab", true));
            }
            if frame == 4 {
                assert(state.focus == 2);
                assert(gfx::inject_key("Tab", false));
                assert(gfx::inject_key("Space", true));
            }
            if frame == 5 {
                let pixels = gfx::read_pixels(gfx::screen());
                assert(pixels[4 * (60 * 360 + 80)] > 192);
                assert(pixels[4 * (60 * 360 + 20)] == 0);
                assert(gfx::inject_key("Space", false));
                for i in 2 {
                    gfx::inject_mouse(80, 60, gfx::MOUSE_LEFT, true);
                    gfx::inject_mouse(80, 60, gfx::MOUSE_LEFT, false);
                }
            }
            if frame == 6 {
                assert(data.count == 3 && actions.len == 2);
                assert(gfx::inject_key("R", true));
            }
            if frame == 7 {
                assert(data.count == 0);
                gfx::inject_mouse(80, 60, gfx::MOUSE_LEFT, true);
            }
            if frame == 8 {
                assert(state.capture == 1);
                assert(gfx::inject_focus(false));
            }
            if frame == 9 {
                assert(state.capture == 0 && state.focus == 0);
                break;
            }
        }
    }
    if smoke {
        let final = models.read(model);
        assert(final && final.count == 0 && final.mode.checked && frame == 9);
        assert(wakes > 0);
        print("Button smoke passed, timer wakeups ", wakes);
    }
}
