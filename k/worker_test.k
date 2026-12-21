import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.background;
import channel;

struct Document { edits: i64 }
thread_fn producer(queue: channel::Channel<background::Result<Document, i64>>, view: kgpui::View<Document>) {
    for i in 5 { assert(background::post(queue, view, i + 1) == 1); }
}
fn main() {
    priority_and_cancel();
    stress();
    pooled();
    var app = kgpui::App<bool> { .. };
    var store = kgpui::Store<Document> { .. };
    let entity = store.create(Document { 0 });
    let a = app.open_window(1);
    let b = app.open_window(2);
    let view = app.attach(store, entity, a);
    let queue = channel::open<background::Result<Document, i64>>(16);
    defer channel::release(queue);
    let worker = thread_spawn(producer, queue, view);
    let moved = app.attach(store, entity, b);
    assert(!app.attached(store, view) && app.attached(store, moved));
    let restored = app.attach(store, entity, a);
    assert(!app.attached(store, view) && app.attached(store, restored));
    thread_wait(worker);
    let fresh = thread_spawn(producer, queue, restored);
    thread_wait(fresh);
    let stale = background::drain(queue, app, store, 5) { model, value => model.edits += value; };
    assert(stale.received == 5 && stale.applied == 0);
    let accepted = background::drain(queue, app, store, 3) { model, value => model.edits += value; };
    assert(accepted.received == 3 && accepted.applied == 3);
    assert(app.close_window(a));
    let reused = app.open_window(3);
    assert(reused.slot == a.slot && !app.attached(store, restored));
    let late = background::drain(queue, app, store, 5) { model, value => model.edits += value; };
    assert(late.received == 2 && late.applied == 0);
    let data = store.read(entity);
    assert(data && data.edits == 6);
    let attached = app.attach(store, entity, b);
    assert(app.unmount(store, attached) && !app.attached(store, attached));
    channel::close(queue);
    print("Worker delivery and window migration passed");
}

thread_fn square(ports: background::Ports<Document, i64, i64>) {
    background::serve(ports) { x => x * x };
}
fn pooled() {
    var app = kgpui::App<bool> { .. };
    var store = kgpui::Store<Document> { .. };
    let entity = store.create(Document { 0 });
    let owner = app.open_window(1);
    var pool = background::Pool<Document, i64, i64> { .. };
    defer pool.release_pool();
    for iteration in 4 {
        let started = pool.start_pool(4, 64) { ports => thread_spawn(square, ports) };
        assert(started);
        let stale = app.attach(store, entity, owner);
        assert(pool.offer(stale, 1000));
        let view = app.attach(store, entity, owner);
        for i in 63 { assert(pool.offer(view, i + 1)); }
        assert(!pool.offer(view, 0));
        assert(pool.stop() && !pool.offer(view, 1));
        var applied = 0;
        while pool.pending > 0 {
            let result = pool.collect_results(app, store, 7) { model, x => model.edits += x; };
            assert(result.received > 0 && result.received <= 7);
            applied += result.applied;
        }
        assert(applied == 63);
        let data = store.read(entity);
        assert(data && data.edits == (iteration + 1) * 85344);
        pool.release_pool();
    }
    print("Bounded worker pool passed");
}

// Block the worker at known points. No sleeps or scheduler timing assumptions.
thread_fn ordered(ports: background::Ports<Document, i64, i64>, gate: channel::Channel<i64>, seen: channel::Channel<i64>) {
    let begin, ok = channel::recv_async(gate).join();
    assert(ok);
    background::serve_cancelable(ports) { x, cancel =>
        assert(channel::try_send(seen, x) == 1);
        if x == 10 {
            let proceed, ready = channel::recv_async(gate).join();
            assert(ready && cancel.cancelled());
        }
        x
    };
}
fn priority_and_cancel() {
    var app = kgpui::App<bool> { .. };
    var store = kgpui::Store<Document> { .. };
    let model = store.create(Document { 0 });
    let owner = app.open_window(1);
    let view = app.attach(store, model, owner);
    let gate = channel::open<i64>(1);
    let seen = channel::open<i64>(16);
    defer channel::release(gate);
    defer channel::release(seen);
    var pool = background::Pool<Document, i64, i64> { .. };
    defer pool.release_pool();
    let started = pool.start_pool(1, 10) { ports => thread_spawn(ordered, ports, gate, seen) };
    assert(started);
    let idle = pool.submit_work(view, 1, background::Priority.Idle);
    let normal = pool.submit_work(view, 2);
    let waiting = pool.submit_work(view, 3);
    let running = pool.submit_work(view, 10, background::Priority.User);
    for i in 6 { assert(pool.submit_work(view, 11 + i, background::Priority.User) > 0); }
    assert(pool.cancel_work(waiting) && !pool.cancel_work(waiting));
    assert(!pool.offer(view, 100));
    assert(channel::try_send(gate, 1) == 1);
    let first, ok = channel::recv_async(seen).join();
    assert(ok && first == 10 && pool.cancel_work(running));
    assert(channel::try_send(gate, 1) == 1);
    assert(pool.stop());
    for expected in [11, 2, 12, 13, 1, 14, 15, 16] {
        let actual, status = channel::try_recv(seen);
        assert(status == 1 && actual == expected);
    }
    assert(channel::len(seen) == 0 && pool.cancel_work(normal));
    var applied: i64[>..<] = [];
    let d = pool.collect_results(app, store, 11) { data, x => data.edits += x; applied.push(x); };
    assert(d.closed && d.received == 10 && d.applied == 7 && pool.pending == 0);
    assert(applied == [11, 12, 13, 1, 14, 15, 16] && !pool.cancel_work(idle));
    pool.release_pool();
    let again = pool.start_pool(1, 2) { ports => thread_spawn(square, ports) };
    assert(again);
    let next = pool.submit_work(view, 1);
    assert(next > running && !pool.cancel_work(running));
    pool.cancel_all();
    assert(pool.stop());
    let cancelled = pool.collect_results(app, store, 2) { data, x => assert(false); };
    assert(cancelled.received == 1 && cancelled.applied == 0 && pool.tokens.count == 0);
    print("Priority ordering and three cancellation races passed");
}
thread_fn echo(ports: background::Ports<Document, i64, i64>) {
    background::serve(ports) { x => x };
}
fn stress() {
    var app = kgpui::App<bool> { .. };
    var store = kgpui::Store<Document> { .. };
    let model = store.create(Document { 0 });
    let owner = app.open_window(1);
    let view = app.attach(store, model, owner);
    var pool = background::Pool<Document, i64, i64> { .. };
    defer pool.release_pool();
    let ok = pool.start_pool(4, 64) { ports => thread_spawn(echo, ports) };
    assert(ok);
    var seen = [false; 4096];
    var sent = 0;
    while sent < seen.len || pool.pending > 0 {
        while sent < seen.len && pool.pending < pool.capacity {
            let lane = if sent % 3 == 0 { background::Priority.Idle } else if sent % 3 == 1 { background::Priority.User } else { background::Priority.Normal };
            let id = pool.submit_work(view, sent, lane);
            assert(id > 0);
            if sent % 4 == 0 { assert(pool.cancel_work(id)); }
            sent++;
        }
        let d = pool.collect_results(app, store, 9) { data, x =>
            assert(x % 4 != 0 && !seen[x]);
            seen[x] = true;
            data.edits++;
        };
        assert(!d.closed && d.received <= 9);
    }
    assert(pool.stop() && pool.tokens.count == 0);
    for i in seen.len { assert(seen[i] == (i % 4 != 0)); }
    let result = store.read(model);
    assert(result && result.edits == 3072);
    print("4096 mixed-priority jobs, 1024 cancellations passed");
}
