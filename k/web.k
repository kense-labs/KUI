import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import gallery;
import kui from "./kui";
import math;
import kgpui.browser;
import os;
import std;

fn main() {
    let argv = args();
    let stream = argv.len == 1;
    assert(stream || argv.len >= 28);
    var values = [0; 27];
    if !stream {
        for i in values.len {
            let value, ok = parse_int(argv[i + 1]);
            assert(ok);
            values[i] = value;
        }
    }
    var model = gallery::Model { .. };
    if !stream {
        model.count = values[0];
        model.mode.checked = values[1] != 0;
        model.mode.slide = kgpui::Slide { values[14] / 1000000.0, values[16] / 1000000.0, values[15] };
        model.mode.fade = values[17] / 1000000.0;
        model.mode.hover = restore(values, 18);
        model.mode.press = restore(values, 22);
    }
    var state = kgpui::State { values[2], values[3], 0, values[4] != 0 };
    var tree = kgpui::Tree { .. };
    gallery::build(tree);
    tree.nodes[0].offset = values[10] / 1000.0;
    var fingers = kgpui::Touches { .. };
    if !stream && argv.len > 28 {
        assert(argv.len >= 31 && (argv.len - 31) % 3 == 0);
        fingers.origin_x = arg(argv[28]);
        fingers.origin_y = arg(argv[29]);
        fingers.panning = arg(argv[30]) != 0;
        for i in (argv.len - 31) / 3 {
            let at = 31 + 3 * i;
            fingers.points.push(kgpui::Contact { 0, arg(argv[at]) as u64, arg(argv[at + 1]), arg(argv[at + 2]) });
        }
    }
    var scene = kgpui::Scene { .. };
    var app = kgpui::App<bool> { .. };
    let window = app.open_window(100);
    defer app.shutdown();
    var last = Frame { .. };
    if !stream && values[26] > 0 { last.pulse = app.schedule(window, values[26], gallery::mode.id); }
    loop {
        if stream {
            var line: u8[>..] = [];
            if !read_line(line) { break; }
            var start = 0;
            var field = 0;
            for i in line.len + 1 {
                if i == line.len || line[i] == 32 {
                    let v, ok = parse_int(line[start..i]);
                    assert(ok && field < 8);
                    values[if field >= 5 { 6 + field } else { 5 + field }] = v;
                    field++;
                    start = i + 1;
                }
            }
            assert(field == 8);
        }
        update(tree, state, model, scene, values, last, app, window, fingers);
        if !stream { break; }
        flush_stdout();
    }
}

struct Frame { reduced: bool, pulse: i64 }
fn update(tree: kgpui::Tree&, state: kgpui::State&, model: gallery::Model&, scene: kgpui::Scene&, values: const i64[:], last: Frame&, app: kgpui::App<bool>&, window: kgpui::Entity<kgpui::Window>, fingers: kgpui::Touches&) {
    let event = values[5];
    let input = kgpui::Input { values[6], values[7], event == 1, event == 2, event == 3 || event == 4, event == 4, event == 5 || event == 7, event == 6 };
    let bounds = tree.nodes[0].bounds;
    if bounds.w != values[8] || bounds.h != values[9] {
        tree.layout(kgpui::Rect { 0, 0, values[8], values[9] });
    }
    var change = kgpui::TouchChange { .. };
    if event == 6 { fingers.clear_touches(state); }
    if event >= 10 && event <= 13 {
        let phases = [kgpui::TouchPhase.Begin, kgpui::TouchPhase.Move, kgpui::TouchPhase.End, kgpui::TouchPhase.Cancel];
        change = fingers.touch(tree, state, phases[event - 10], kgpui::Contact { 0, values[11] as u64, input.x, input.y });
        if change.dx != 0 || change.dy != 0 { let moved = tree.pan_at(fingers.origin_x, fingers.origin_y, -change.dx, -change.dy); }
    } else if event == 7 {
        state.focus = values[11];
        state.keyboard = true;
    } else if values[11] != 0 {
        let moved = tree.scroll_at(input.x, input.y, values[11]);
    }
    let previous = state.hover;
    let action = if event >= 10 || (event == 0 && fingers.points.len > 0) { change.action }
        else { kgpui::dispatch(state, tree.targets, input) };
    if input.tab || event == 7 { tree.reveal(state.focus); }
    let now = values[12];
    let reduced = values[13] != 0;
    if action > 0 { let token = app.submit(window, action); }
    let steps = app.advance(now, 64) { work =>
        if work.serial > 0 { last.pulse = 0; }
        else { gallery::apply(model, work.action, now, reduced); }
        true
    };
    let repaint = app.take_frame(window);
    if !repaint && event == 0 && values[11] == 0 && previous == state.hover && scene.commands.len > 0 &&
       last.reduced == reduced && bounds.w == values[8] && bounds.h == values[9] {
        print("reuse");
        return;
    }
    let held = event == 5 || (state.keyboard && model.mode.press.target && event != 8 && event != 7 && !input.tab);
    gallery::mode.feedback(model.mode, state, held, now, reduced);
    gallery::paint(tree, state, model, scene, now, reduced);
    last.reduced = reduced;
    gallery::animation(app, window, last.pulse, model.mode.animating(now, reduced), now);
    let deadline = app.next_wake(now);
    print(model.count, " ", if model.mode.checked { 1 } else { 0 }, " ", state.focus, " ", state.capture, " ", if state.keyboard { 1 } else { 0 }, " ", tree.nodes[0].offset, " ",
        round(model.mode.slide.from * 1000000) as i64, " ", model.mode.slide.at, " ", deadline, " ", round(model.mode.slide.velocity * 1000000) as i64, " ", round(model.mode.fade * 1000000) as i64, " ", save(model.mode.hover), " ", save(model.mode.press));
    if event >= 10 || fingers.points.len > 0 || event == 6 {
        print("touch 0 ", fingers.points.len, " ", change.dx, " ", change.dy, " ", change.scale, " ", change.rotation,
            " ", fingers.origin_x as! i64, " ", fingers.origin_y as! i64, " ", if fingers.panning { 1 } else { 0 });
        for p in fingers.points { print("touch 1 ", p.finger, " ", p.x as! i64, " ", p.y as! i64); }
    }
    if event == 9 {
        let hit = tree.inspect_at(input.x, input.y) { item =>
            let r = item.bounds;
            let v = item.visible;
            print("inspect ", item.id, " ", item.parent, " ", r.x, " ", r.y, " ", r.w, " ", r.h, " ", v.x, " ", v.y, " ", v.w, " ", v.h, " ", item.offset, " ", item.limit);
        };
        print("inspect-end ", tree.order.len, " ", tree.targets.len, " ", scene.commands.len, " ", scene.bytes.len);
    }
    browser::present(scene);
}

fn restore(values: const i64[:], at: i64) -> kgpui::Transition {
    kgpui::Transition { kgpui::Slide { values[at] / 1000000.0, values[at + 1] / 1000000.0, values[at + 2] }, values[at + 3] != 0 }
}
fn save(s: kgpui::Transition) -> u8[>..] {
    str(round(s.slide.from * 1000000) as i64, " ", round(s.slide.velocity * 1000000) as i64, " ", s.slide.at, " ", if s.target { 1 } else { 0 })
}

fn arg(text: const u8[:]) -> i64 {
    let v, ok = parse_int(text);
    assert(ok);
    v
}
