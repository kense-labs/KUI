import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
fn main() {
    var store = kgpui::Store<i64> { .. };
    var bus = kgpui::Emitter<i64, i64> { .. };
    let a = store.create(0);
    let b = store.create(0);
    let first = bus.subscribe(store, a);
    bus.emit(1);
    let second = bus.subscribe(store, b);
    bus.emit(2);
    bus.emit(2);
    let n = bus.deliver(store) { model, event =>
        model = model * 10 + event;
        if event == 1 {
            assert(bus.unsubscribe(second));
            bus.emit(3);
        }
    };
    assert(n == 3 && bus.queue.len == 1 && store.entries[a.slot].value == 122 && store.entries[b.slot].value == 0);
    let more = bus.deliver(store) { model, event => model = model * 10 + event; };
    assert(more == 1 && store.entries[a.slot].value == 1223);
    bus.emit(7);
    assert(store.destroy(a));
    let replacement = store.create(4);
    let stale = bus.deliver(store) { model, event => assert(false); };
    assert(stale == 0 && store.entries[replacement.slot].value == 4 && !bus.unsubscribe(first));
    assert(bus.subscribe(store, a) == 0 && bus.listeners.len == 0);
    for i in 1024 {
        let id = bus.subscribe(store, replacement);
        if i % 3 == 1 { assert(bus.unsubscribe(id)); }
    }
    bus.emit(1);
    let fanout = bus.deliver(store) { model, event => model += event; };
    assert(fanout == 683 && store.entries[replacement.slot].value == 687);
    print("Typed event ordering, deferred delivery, unsubscribe and stale entity rejection passed");
}
