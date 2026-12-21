import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
fn main() {
    lifecycle();
    observer_removal();
    layout_cases();
    geometry_cases();
    wrapping();
    reconcile();
    scroll_equivalence(false);
    scroll_equivalence(true);
    reverse_scroll();
    lists();
    virtual_rows();
    modal();
    windows();
    async_cases();
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { scroll: true, .. });
    let a = tree.add(root, 2, kgpui::Style { basis: 140, .. });
    tree.interact(a, true, true);
    tree.layout(kgpui::Rect { 0, 0, 100, 100 });
    assert(tree.scroll_at(50, 50, 12));
    assert(tree.nodes[a].bounds.y == -12);
}
struct Model { count: i64 }
fn lifecycle() {
    var store = kgpui::Store<Model> { .. };
    let entity = store.create(Model { 0 });
    let sub = store.observe(entity, 1);
    let second = store.observe(entity, 1);
    let third = store.observe(entity, 2);
    let changed = store.change(entity) { value => value.count++; };
    let again = store.change(entity) { value => value.count++; };
    assert(changed && again);
    let current = store.read(entity);
    assert(current && current.count == 2);
    assert(store.detach(third));
    var views: i64[>..<] = [];
    store.flush(views);
    assert(views.len == 1 && views[0] == 1);
    store.flush(views);
    assert(views.len == 0);
    assert(store.destroy(entity));
    assert(!store.detach(sub) && !store.detach(second));
    let replacement = store.create(Model { 7 });
    assert(!store.alive(entity) && store.alive(replacement));
    assert(!store.destroy(entity));
    assert(store.read(entity) == null);
}

fn layout_cases() {
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Row, gap: 10, .. });
    let col = tree.add(root, 2, kgpui::Style { basis: 60, minimum: 50, shrink: 1, grow: 1, scroll: true, .. });
    let sibling = tree.add(root, 3, kgpui::Style { basis: 60, shrink: 1, grow: 2, .. });
    let top = tree.add(col, 4, kgpui::Style { basis: 70, .. });
    let bottom = tree.add(col, 5, kgpui::Style { basis: 70, .. });
    assert(tree.add(col, 4, kgpui::Style { .. }) == -1);
    assert(tree.add(100, 6, kgpui::Style { .. }) == -1);
    tree.interact(top, true, true);
    tree.interact(bottom, true, true);
    tree.interact(sibling, true, true);
    tree.layout(kgpui::Rect { 0, 0, 100, 90 });
    assert(tree.nodes[col].bounds.w == 50 && tree.nodes[sibling].bounds.w == 40);
    assert(tree.targets[1].id == 5 && tree.targets[1].bounds.h == 20);
    tree.reveal(5);
    assert(tree.nodes[col].offset == 50 && tree.targets[0].bounds.h == 20);
    assert(!tree.scroll_at(5, 30, 100));
    tree.reveal(4);
    assert(tree.nodes[col].offset == 0);
    tree.layout(kgpui::Rect { 0, 0, 190, 150 });
    assert(tree.nodes[col].bounds.w == 80 && tree.nodes[sibling].bounds.w == 100);
    let bindings = [kgpui::Binding { 0, 1, 0, 7 }, kgpui::Binding { 2, 1, 0, 8 }, kgpui::Binding { 4, 1, 0, 9 }];
    assert(tree.resolve(4, 1, 0, bindings) == 9);
    assert(tree.resolve(5, 1, 0, bindings) == 8);
    assert(tree.resolve(3, 1, 0, bindings) == 7);
    assert(tree.resolve(3, 1, 1, bindings) == 0);
    let visible = kgpui::uniform_list(1000000, 20, 100, 210, 1);
    assert(visible.first == 9 && visible.end == 17 && visible.offset == -30);
    let end = kgpui::uniform_list(100, 20, 100, 3000, 0);
    assert(end.first == 95 && end.end == 100);
    let motion = kgpui::Tween { 10, 30, 1, 2 };
    assert(motion.sample(2, false) == 20 && motion.sample(1, true) == 30);
}

fn geometry_cases() {
    var tree = kgpui::Tree { .. };
    let parent = tree.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Row, justify: kgpui::Justify.Between, align: kgpui::Align.Center, .. });
    let a = tree.add(parent, 2, kgpui::Style { maximum: 50, fraction: 0.2, cross: 30, grow: 1, .. });
    let b = tree.add(parent, 3, kgpui::Style { maximum: 120, basis: 40, grow: 1, .. });
    tree.layout(kgpui::Rect { 10, 20, 160, 100 });
    assert(tree.nodes[a].bounds.w == 50 && tree.nodes[a].bounds.y == 55);
    assert(tree.nodes[b].bounds.w == 110);
    tree.layout(kgpui::Rect { 10, 20, 250, 100 });
    assert(tree.nodes[b].bounds.x == 140 && tree.nodes[b].bounds.w == 120);
    let host = kgpui::Rect { 10, 20, 250, 100 };
    let popup = kgpui::anchored(host, kgpui::Rect { 220, 90, 20, 20 }, 100, 50, 4);
    assert(popup.x == 160 && popup.y == 36);
    var grid = kgpui::Tree { .. };
    assert(grid.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Grid { 0, 10 }, .. }) == -1);
    let root = grid.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Grid { 3, 40 }, gap: 5, scroll: true, .. });
    for i in 10 {
        let index = grid.add(root, i + 2, kgpui::Style { .. });
        grid.interact(index, true, true);
    }
    grid.layout(kgpui::Rect { 0, 0, 310, 85 });
    assert(grid.targets[2].bounds.x == 210 && grid.targets[3].bounds.y == 45);
    assert(grid.targets[6].bounds.h == 0);
    grid.reveal(11);
    assert(grid.nodes[root].offset == 90);
    assert(grid.targets[9].bounds.y == 45 && grid.targets[0].bounds.h == 0);
}

fn lists() {
    var h = kgpui::Heights { .. };
    assert(h.reset(10000, 20));
    assert(h.measure(0, 40));
    assert(h.measure(2, 5));
    assert(h.prefix(3) == 65 && h.prefix(10000) == 200005);
    assert(!h.measure(10, 0) && !h.measure(10000, 10));
    let range = h.visible(25, 40, 0);
    assert(range.first == 1 && range.end == 3 && range.offset == 0);
    assert(h.visible(25, 41, 0).end == 4);
    assert(h.visible(25, 999999, 1).end == 10000);
    assert(h.reset(71, 10));
    for i in 71 { assert(h.measure(i, i % 7 + 1)); }
    // Compare against a linear reference at every integer boundary.
    for y in 300 {
        var top = 0;
        var index = 0;
        while index < 71 && top + index % 7 + 1 <= y {
            top += index % 7 + 1;
            index++;
        }
        assert(h.row_at(y) == index && h.prefix(index) == top);
    }
}

fn modal() {
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Stack, .. });
    let opener = tree.add(root, 2, kgpui::Style { .. });
    let dialog = tree.add(root, 3, kgpui::Style { .. });
    let button = tree.add(dialog, 4, kgpui::Style { basis: 30, .. });
    tree.nodes[dialog].hidden = true;
    tree.interact(opener, true, true);
    tree.interact(button, true, true);
    tree.layout(kgpui::Rect { 0, 0, 120, 100 });
    assert(tree.targets.len == 1 && tree.targets[0].id == 2);
    var state = kgpui::State { focus: 2, capture: 2, .. };
    assert(tree.open_scope(state, dialog));
    assert(state.capture == 0 && state.focus == 4);
    assert(tree.targets.len == 1 && tree.targets[0].id == 4);
    assert(kgpui::dispatch(state, tree.targets, kgpui::Input { tab: true, .. }) == 0 && state.focus == 4);
    let bindings = [kgpui::Binding { 1, 2, 0, 10 }, kgpui::Binding { 0, 2, 0, 20 }];
    assert(tree.resolve(4, 2, 0, bindings) == 0);
    var log: i64[>..] = [];
    let stopped = tree.propagate(4) { id, phase =>
        let capture = match phase { Capture => true, Bubble => false };
        log.push(if capture { id } else { -id });
        !capture && id == 4
    };
    assert(stopped && log.len == 3 && log[0] == 3 && log[1] == 4 && log[2] == -4);
    assert(tree.close_scope(state));
    assert(state.focus == 2 && tree.targets.len == 1 && !tree.nodes[button].active);
    assert(!tree.close_scope(state));
}

fn windows() {
    var app = kgpui::App<Model> { .. };
    let a = app.open_window(11);
    let b = app.open_window(12);
    assert(app.take_frame(a) && !app.take_frame(a));
    assert(app.take_frame(b));
    app.set_global(Model { 20 });
    assert(app.take_frame(a) && app.take_frame(b));
    assert(app.activate_window(a));
    let first = app.schedule(a, 20, 1);
    let next = app.schedule(b, 20, 2);
    let third = app.schedule(a, 10, 3);
    let cancel = app.schedule(b, 5, 4);
    assert(app.cancel_timer(cancel) && !app.cancel_timer(cancel));
    assert(app.poll_timer(9).serial == 0);
    assert(app.poll_timer(10).serial == third);
    assert(app.poll_timer(20).serial == first);
    assert(app.poll_timer(21).serial == next);
    for i in 100 {
        let owner = if i % 2 == 0 { a } else { b };
        let timer = app.schedule(owner, (i * 37) % 100, 10 + i);
        assert(timer > 0);
    }
    assert(app.close_window(a));
    let c = app.open_window(13);
    assert(c.slot == a.slot && !app.request_frame(a));
    assert(app.schedule(a, 1, 5) == 0);
    for i in 50 {
        let due = app.poll_timer(100);
        assert(due.owner.slot == b.slot && due.deadline == 2 * i + 1);
    }
    assert(app.poll_timer(100).serial == 0);
}

async fn compute() -> i64 {
    await yield_now();
    await yield_now();
    return 42;
}
fn async_cases() {
    var app = kgpui::App<Model> { .. };
    let w = app.open_window(100);
    assert(app.take_frame(w));
    var pumps = 0;
    let value, ok = app.drive(w, compute()) { pumps++; true };
    assert(ok && value == 42 && pumps >= 2 && app.take_frame(w));
    let cancelled, done = app.drive(w, compute()) { false };
    assert(!done && !app.take_frame(w));
    let stale, published = app.drive(w, compute()) { app.close_window(w) };
    assert(!published && !app.request_frame(w));
}

fn wrapping() {
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Row, gap: 5, scroll: true, wrap: true, .. });
    for i in 7 {
        let node = tree.add(root, 2 + i, kgpui::Style { .. });
        tree.nodes[node].content = kgpui::Size { 50, 20 };
        tree.interact(node, true, true);
    }
    for width in 401 {
        tree.layout(kgpui::Rect { 0, 0, width, 30 });
        let columns = if width < 50 { 1 } else { (width + 5) / 55 };
        for i in 7 {
            let r = tree.nodes[i + 1].bounds;
            assert(r.x == (i % columns) * 55 && r.y == (i / columns) * 25 && r.h == 20);
        }
    }
    tree.layout(kgpui::Rect { 0, 0, 160, 45 });
    tree.reveal(8);
    assert(tree.nodes[root].offset == 25 && tree.targets[6].bounds.h == 20);
    tree.nodes[1].hidden = true;
    tree.layout(kgpui::Rect { 0, 0, 160, 45 });
    assert(tree.targets.len == 6 && tree.nodes[root].limit == 0 && tree.nodes[2].bounds.x == 0);
    var nested = kgpui::Tree { .. };
    let outer = nested.add(-1, 1, kgpui::Style { align: kgpui::Align.Center, .. });
    let row = nested.add(outer, 2, kgpui::Style { flow: kgpui::Flow.Row, gap: 4, inset_x: 8, inset_y: 2, .. });
    let first = nested.add(row, 3, kgpui::Style { .. });
    let last = nested.add(row, 4, kgpui::Style { .. });
    nested.nodes[first].content = kgpui::Size { 40, 20 };
    nested.nodes[last].content = kgpui::Size { 60, 24 };
    nested.layout(kgpui::Rect { 0, 0, 200, 100 });
    assert(nested.nodes[row].bounds.w == 120 && nested.nodes[row].bounds.h == 28);
    assert(nested.nodes[last].bounds.x == 92);
}

fn reconcile() {
    var tree = kgpui::Tree { .. };
    var state = kgpui::State { .. };
    let viewport = kgpui::Rect { 0, 0, 100, 60 };
    for pass in 3 {
        let built = tree.rebuild(state, viewport) { draft =>
            let root = draft.add(-1, 1, kgpui::Style { scroll: true, .. });
            for i in 4 {
                let id = if pass == 0 { 2 + i } else { 5 - i };
                let index = draft.add(root, id, kgpui::Style { basis: 30, .. });
                let enabled = id != 3 || pass < 2;
                draft.interact(index, enabled, enabled);
            }
            true
        };
        assert(built);
        if pass == 0 {
            assert(tree.scroll_at(10, 10, 30));
            let action = kgpui::dispatch(state, tree.targets, kgpui::Input { down: true, x: 10, y: 10, .. });
            assert(action == 0 && state.focus == 3 && state.capture == 3);
        } else if pass == 1 {
            assert(tree.targets[2].id == 3 && tree.nodes[0].offset == 30);
            assert(state.capture == 3 && state.focus == 3);
        } else { assert(state.capture == 0 && state.focus == 0); }
    }
    let failed = tree.rebuild(state, viewport) { draft =>
        let root = draft.add(-1, 1, kgpui::Style { .. });
        draft.add(root, 1, kgpui::Style { .. }) >= 0
    };
    assert(!failed && tree.targets.len == 4 && tree.nodes[0].offset == 30);
}

fn virtual_rows() {
    var rows = kgpui::Heights { .. };
    assert(rows.reset(1000, 20));
    var view = kgpui::ListView { kgpui::Rect { 10, 15, 100, 60 }, 0, 1 };
    assert(view.reveal_row(rows, 9) && view.offset == 140);
    assert(view.resize_row(rows, 2, 30) && view.offset == 150);
    var hits: i64[>..] = [];
    view.each_row(rows) { i, row, mask => if mask.h > 0 { hits.push(i); } };
    assert(hits.len == 3 && hits[0] == 7 && hits[2] == 9);
    assert(view.reveal_row(rows, 999));
    assert(!view.reveal_row(rows, 1000));
    assert(view.offset == rows.prefix(1000) - 60);
}

fn scroll_equivalence(reverse: bool) {
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { flow: kgpui::Flow.Row, gap: 3, inset_x: 5, scroll: true, reverse: reverse, .. });
    for col in 3 {
        let panel = tree.add(root, 2 + col, kgpui::Style { gap: 2, inset_y: 7, basis: 120, scroll: true, reverse: reverse, .. });
        for row in 20 {
            let item = tree.add(panel, 10 + col * 20 + row, kgpui::Style { basis: 25, .. });
            tree.interact(item, true, true);
        }
    }
    let bounds = kgpui::Rect { 7, 9, 200, 180 };
    tree.layout(bounds);
    for frame in 160 {
        tree.set_offset(root, frame * 1.25);
        tree.set_offset(1, frame * 2.5);
        tree.set_offset(22, 400 - frame * 2.5);
        var hits: kgpui::Target[>..] = [];
        hits.append(tree.targets);
        tree.layout(bounds);
        for i in hits.len {
            let a = hits[i].bounds;
            let b = tree.targets[i].bounds;
            assert(a.x == b.x && a.y == b.y && a.w == b.w && a.h == b.h);
        }
    }
}

fn observer_removal() {
    var store = kgpui::Store<Model> { .. };
    let first = store.create(Model { 0 });
    let second = store.create(Model { 0 });
    var ids:   i64[>..]  = [];
    var views: i64[>..<] = [];
    for i in 1000 {
        ids.push(store.observe(first, i + 1));
        let other = store.observe(second, i + 1);
    }
    let one = store.change(first) { value => value.count++; };
    for i in 500 { assert(store.detach(ids[2 * i])); }
    let two = store.change(second) { value => value.count++; };
    assert(one && two);
    store.flush(views);
    assert(views.len == 1000);
    for i in 500 { assert(views[i] == 2 * i + 2 && views[500 + i] == 2 * i + 1); }
    let again = store.change(first) { value => value.count++; };
    assert(again && store.destroy(first));
    let replacement = store.create(Model { 0 });
    let id = store.observe(replacement, 1001);
    store.flush(views);
    assert(views.len == 0 && store.detach(id));
    assert(store.destroy(second) && store.observers.count == 0);
}

fn reverse_scroll() {
    for wrap in [true, false] {
        var tree = kgpui::Tree { .. };
        let flow = if wrap { kgpui::Flow.Row } else { kgpui::Flow.Column };
        let root = tree.add(-1, 1, kgpui::Style { flow: flow, scroll: true, wrap: wrap, reverse: true, wrap_reverse: true, .. });
        for i in 8 {
            let child = tree.add(root, i + 2, kgpui::Style { basis: if wrap { 100 } else { 25 }, cross: if wrap { 25 } else { 100 }, .. });
            tree.interact(child, true, true);
        }
        let bounds = kgpui::Rect { 0, 0, 100, 60 };
        tree.layout(bounds);
        assert(tree.nodes[1].bounds.y == 35 && tree.nodes[8].bounds.y == -140);
        assert(tree.scroll_at(50, 45, -15));
        assert(tree.nodes[root].offset == 15 && tree.targets[0].bounds.h == 10);
        tree.reveal(9);
        assert(tree.nodes[root].offset == 140 && tree.targets[7].bounds.y == 0 && tree.targets[7].bounds.h == 25);
        tree.layout(bounds);
        assert(tree.nodes[8].bounds.y == 0 && tree.targets[7].bounds.h == 25);
        tree.reveal(2);
        assert(tree.nodes[root].offset == 0 && tree.nodes[1].bounds.y == 35);
    }
}
