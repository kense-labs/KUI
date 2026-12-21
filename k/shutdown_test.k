import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
fn main() {
    var app = kgpui::App<i64> { .. };
    var models = kgpui::Store<i64> { .. };
    let a = app.open_window(1);
    let b = app.open_window(2);
    let model = models.create(1);
    let subscription = models.observe(model, 1);
    let view = app.attach(models, model, a);
    let moved = app.publish(models, view) { value =>
        value++;
        let now = app.attach(models, model, b);
    };
    assert(!moved && models.entries[0].value == 1 && models.pending.len == 0);
    let outer = models.change(model) { value =>
        let inner = models.change(model) { other => other += 2; };
        assert(inner);
        value++;
    };
    assert(!outer && models.entries[0].value == 3 && models.pending.len == 1);
    let timer = app.schedule(a, 10, 1);
    let job = app.submit(b, 1);
    let current = app.attach(models, model, b);
    let aborted = app.publish(models, current) { value => value++; app.shutdown(); };
    assert(!aborted && models.entries[0].value == 3);
    app.shutdown();
    assert(!app.take_frame(a) && !app.cancel_job(job) && !app.cancel_timer(timer));
    let dead = app.open_window(3);
    assert(dead.generation == 0 && !app.request_frame(dead));
    models.dispose_store();
    models.dispose_store();
    assert(models.pending.len == 0 && !models.detach(subscription) && !models.alive(model));
    let fresh = models.create(0);
    assert(fresh.slot == model.slot && fresh.generation != model.generation);
    let changed = models.change(fresh) { value =>
        assert(models.destroy(fresh));
        let reuse = models.create(9);
        value = 10;
    };
    assert(!changed && models.entries[0].value == 9);
    print("Shutdown and reentrant updates passed");
}
