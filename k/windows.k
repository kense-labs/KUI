extern fn inject_visibility(id: u32, phase: i32) -> bool = "kg_test_visibility";
extern fn inject_move(id: u32, x: f32, y: f32) -> bool = "kg_test_move";
extern fn inject_touch(id: u32) -> bool = "kg_test_touch";
extern fn inject_button(id: u32, x: f32, y: f32, down: bool) -> bool = "kg_window_button";
import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.desktop;
import notify from "./hosts/notify";
import kgpui.background;
import kui from "./kui";
import sdl from "./hosts/sdl";
import gfx;
import ui;
import font;
import shaping from "./hosts/shaping";
import std;
import os;

let control = kui::Button { 1, "Count", kui::Variant.Primary, kui::Size.Md, false, false };
let viewport = kgpui::Rect { 0, 0, 260, 108 };
fn main() {
    let argv = args();
    let smoke = argv.len == 2 && argv[1] == "--smoke";
    assert(gfx::open_headless(260, 108));
    defer gfx::close();
    assert(gfx::frame());
    let ctx = font::create();
    assert(ctx.id != 0);
    defer ui::destroy(ctx);
    var labels = shaping::Labels { font: shaping::make_font(font::data(), 14), .. };
    defer labels.dispose_labels();
    var app = kgpui::App<bool> { .. };
    defer app.shutdown();
    var windows = [sdl::Surface { .. }; 2];
    windows[0] = sdl::open(app, 100, "KUI / A", 260, 108, smoke);
    windows[1] = sdl::open(app, 100, "KUI / B", 260, 108, smoke);
    defer { for i in 2 { windows[i].close(app); } }
    assert(windows[0].id != 0 && windows[1].id != 0 && windows[0].id != windows[1].id);
    if smoke {
        wake_test(windows[0].owner, app);
        wake_stress(windows[1].owner, app);
    }
    var counts = [0; 2];
    var paints = [0; 2];
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 100, kgpui::Style { inset_x: 32, inset_y: 32, .. });
    let button = control.mount(tree, root);
    tree.layout(viewport);
    var scene = kgpui::Scene { .. };
    var images = desktop::Images { .. };
    defer { images.evict(true); }
    var touchesA = kgpui::Touches { .. };
    var touchesB = kgpui::Touches { .. };
    var contacts = 0;
    var transfer = kgpui::Transfer<i64> { .. };
    var delivered = 0;
    var before_hide = 0;
    var step = 0;
    while windows[0].id != 0 || windows[1].id != 0 {
        var event = sdl::Event { .. };
        var text: u8[>..] = [];
        var wait: i32     = if smoke { 0 } else { app.wait_ms(clock_ns() / 1000000) };
        loop {
            text.clear();
            if !sdl::poll(event, text, wait) { break; }
            wait = 0;
            if event.kind == sdl::QUIT { assert(!smoke); return; }
            if event.kind == sdl::KEY_DOWN && event.key == gfx::scancode("Escape") { event.kind = sdl::CLOSE; }
            // Drag the counter from either surface to copy its current value.
            // Both surfaces share the immutable button geometry, not their state.
            if event.obscures() || event.kind == sdl::CLOSE || event.kind == sdl::BLUR || event.kind == sdl::DOWN {
                transfer.cancel_transfer(app);
            }
            if event.kind == sdl::MOVE || event.kind == sdl::UP {
                let hit = sdl::destination(event);
                var dest = kgpui::Entity<kgpui::Window> { .. };
                var index = -1;
                for i in 2 {
                    let surface = windows[i];
                    if surface.id == 0 { continue; }
                    if surface.id == hit.id { dest = surface.owner; index = i; }
                    if !transfer.active && event.kind == sdl::MOVE && surface.id != hit.id &&
                        app.entries[surface.owner.slot].value.input.capture == 1 {
                        let started = transfer.begin_transfer(app, surface.owner, 1, counts[i]);
                    }
                }
                if transfer.active {
                    if event.kind == sdl::MOVE {
                        let over = transfer.hover_transfer(app, tree.targets, dest, tree.targets, hit.x, hit.y);
                    } else {
                        let value, ok = transfer.finish_transfer(app, tree.targets, dest, tree.targets, hit.x, hit.y);
                        if ok { counts[index] = value; delivered++; }
                    }
                    continue;
                }
            }
            for i in 2 {
                let result = if i == 0 { windows[i].send_touch(app, tree, touchesA, event) } else { windows[i].send_touch(app, tree, touchesB, event) };
                if result.action == 1 { counts[i]++; }
                if result.accepted {
                    if smoke && event.kind == sdl::TOUCH_MOVE {
                        assert(i == 1 && result.count == 2 && result.scale == 2 && result.dx == 32.5);
                    }
                    contacts++;
                }
                if windows[i].send(app, tree, event) == 1 { counts[i]++; }
            }
        }
        for i in 2 {
            let s = windows[i];
            if s.id == 0 || !app.take_frame(s.owner) { continue; }
            ui::input_from_gfx(ctx);
            scene.reset();
            let theme = kui::theme(i == 1);
            scene.draw(viewport, viewport, theme.surface, kgpui::Paint.Fill { 0 });
            let label = str("Clicks  ", counts[i]);
            var state = app.entries[s.owner.slot].value.input;
            if transfer.active && kgpui::same_window(s.owner, transfer.destination) { state.hover = transfer.over; }
            control.paint_button(tree.nodes[button], label, theme, state, scene);
            assert(labels.prepare_labels(ctx, scene, 10000));
            desktop::present(ctx, scene, viewport, images);
            let pixels = gfx::read_pixels(gfx::screen());
            assert(sdl::present_surface(s.id, pixels, 260, 108));
            if smoke { assert(pixels[0] == (if i == 1 { 0 } else { 255 })); }
            paints[i]++;
        }
        step++;
        if !smoke { continue; }
        if step == 1 {
            assert(inject_button(windows[0].id, 50, 50, true));
            assert(inject_button(windows[1].id, 50, 50, false));
        } else if step == 2 {
            assert(counts[0] == 0 && counts[1] == 0);
            assert(inject_button(windows[0].id, 50, 50, false));
        } else if step == 3 {
            assert(counts[0] == 1 && counts[1] == 0);
            assert(inject_button(windows[0].id, 50, 50, true));
            assert(inject_move(windows[1].id, 50, 50));
            assert(inject_button(windows[1].id, 50, 50, false));
        } else if step == 4 {
            assert(delivered == 1 && counts[0] == 1 && counts[1] == 1 && !transfer.active);
            assert(app.entries[windows[0].owner.slot].value.input.capture == 0);
            before_hide = paints[0];
            assert(inject_button(windows[0].id, 50, 50, true));
            assert(inject_visibility(windows[0].id, 0));
            assert(inject_visibility(windows[0].id, 1));
            assert(inject_button(windows[0].id, 50, 50, false));
            assert(inject_button(windows[1].id, 50, 50, true));
            assert(inject_button(windows[1].id, 50, 50, false));
        } else if step == 5 {
            assert(paints[0] == before_hide && counts[0] == 1 && counts[1] == 2);
            assert(!app.drawable_window(windows[0].owner));
            assert(app.entries[windows[0].owner.slot].value.input.capture == 0);
            assert(app.wait_ms(0) == -1);
            assert(inject_visibility(windows[0].id, 2));
        } else if step == 6 {
            assert(!app.drawable_window(windows[0].owner) && paints[0] == before_hide);
            assert(inject_visibility(windows[0].id, 3));
        } else if step == 7 {
            assert(app.drawable_window(windows[0].owner) && paints[0] == before_hide + 1);
            print("SDL minimized and occluded window deferred painting until exposed");
            let stale = windows[0].id;
            windows[0].close(app);
            assert(inject_button(stale, 50, 50, true));
            assert(inject_button(windows[1].id, 50, 50, true));
            assert(inject_button(windows[1].id, 50, 50, false));
        } else if step == 8 {
            assert(counts[0] == 1 && counts[1] == 3 && paints[0] >= 2 && paints[1] >= 2);
            assert(inject_touch(windows[1].id));
        } else {
            assert(contacts == 7 && counts[0] == 1 && counts[1] == 4 && touchesB.points.len == 0);
            break;
        }
    }
    if smoke { assert(step == 9); print("Two SDL windows, counter transfer, multitouch, synthetic mouse suppression and close passed"); }
}

struct Payload { value: i64 }
thread_fn deliver(ports: background::Ports<Payload, i64, i64>) {
    loop {
        let published = background::serve_one(ports) { value, cancel => value * 2 };
        if !published { break; }
        let sent = notify::wake_ui();
    }
}
fn wake_test(owner: kgpui::Entity<kgpui::Window>, app: kgpui::App<bool>&) {
    var pool = background::Pool<Payload, i64, i64> { .. };
    var store = kgpui::Store<Payload> { .. };
    let entity = store.create(Payload { 0 });
    let view = app.attach(store, entity, owner);
    defer pool.release_pool();
    let started = pool.start_pool(1, 2) { ports => thread_spawn(deliver, ports) };
    assert(started && pool.offer(view, 21));
    var event = sdl::Event { .. };
    var text: u8[>..] = [];
    var idle = kgpui::App<bool> { .. };
    let timer_owner = idle.open_window(1);
    assert(idle.take_frame(timer_owner));
    let deadline = clock_ns() + 3000000000;
    loop {
        assert(clock_ns() < deadline);
        text.clear();
        if sdl::poll(event, text, idle.wait_ms(clock_ns() / 1000000, pool.pending)) && event.kind == sdl::WAKE { break; }
    }
    let results = pool.collect_results(app, store, 2) { model, value => model.value = value; };
    let data = store.read(entity);
    assert(results.applied == 1 && pool.pending == 0 && data && data.value == 42);
    let due = clock_ns() / 1000000 + 10;
    let serial = idle.schedule(timer_owner, due, 1);
    loop {
        let now = clock_ns() / 1000000;
        let wait = idle.wait_ms(now);
        if wait == 0 { assert(idle.poll_timer(now).serial == serial && serial > 0); break; }
        assert(wait > 0 && wait <= 10);
        text.clear();
        let received = sdl::poll(event, text, wait);
    }
    idle.shutdown();
    print("SDL worker wake and timer deadline passed");
}

fn wake_stress(owner: kgpui::Entity<kgpui::Window>, app: kgpui::App<bool>&) {
    var pool = background::Pool<Payload, i64, i64> { .. };
    defer pool.release_pool();
    var store = kgpui::Store<Payload> { .. };
    let entity = store.create(Payload { 0 });
    let view = app.attach(store, entity, owner);
    let started = pool.start_pool(4, 64) { ports => thread_spawn(deliver, ports) };
    assert(started);
    var event = sdl::Event { .. };
    var text: u8[>..] = [];
    var submitted = 0;
    var wakes = 0;
    var applied = 0;
    var expected = 0;
    let deadline = clock_ns() + 10000000000;
    while wakes < 4096 {
        assert(clock_ns() < deadline);
        while submitted < 4096 && pool.pending < 64 {
            submitted++;
            let id = pool.submit_work(view, submitted);
            assert(id == submitted);
            if id % 5 == 0 { assert(pool.cancel_work(id)); }
            else { expected += 2 * submitted; }
        }
        text.clear();
        if !sdl::poll(event, text, 20) || event.kind != sdl::WAKE { continue; }
        wakes++;
        // Each worker posts only after publishing its reply. Consume exactly
        // one credit per event to test sustained backpressure and delivery.
        let result = pool.collect_results(app, store, 1) { model, value => model.value += value; };
        assert(result.received == 1);
        applied += result.applied;
    }
    let data = store.read(entity);
    assert(pool.pending == 0 && applied == 3277 && data && data.value == expected);
    print("SDL stress passed, 4096 worker wakes, 819 cancellations");
}
