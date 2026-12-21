import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
fn main() {
    host_budget();
    visibility_test();
    var idle = kgpui::App<bool> { .. };
    let w = idle.open_window(1);
    assert(idle.wait_ms(10) == 0 && idle.take_frame(w));
    assert(idle.wait_ms(10) == -1 && idle.wait_ms(10, 1) == 1000);
    assert(idle.schedule(w, 40, 1) > 0 && idle.wait_ms(10) == 30 && idle.wait_ms(41) == 0);
    idle.shutdown();

    var app = kgpui::App<bool> { .. };
    let a = app.open_window(1);
    let b = app.open_window(2);
    let first = app.submit(a, 1);
    let second = app.submit(b, 2);
    let third = app.submit(a, 3);
    var steps = 0;
    for frame in 1000 {
        let ran = app.pump(7) { token, owner, action =>
            assert(action == steps % 3 + 1);
            steps++;
            false
        };
        assert(ran == 7);
    }
    assert(app.cancel_job(second) && !app.cancel_job(second));
    let replacement = app.submit(b, 4);
    assert(replacement.slot == second.slot && !app.cancel_job(second));
    assert(app.close_window(a));
    assert(!app.cancel_job(first) && !app.cancel_job(third));
    let ran = app.pump(9) { token, owner, action =>
        assert(action == 4);
        true
    };
    assert(ran == 1 && app.head == 0 && app.tail == 0);
    let old = app.submit(b, 5);
    let count = app.pump(10) { token, owner, action =>
        if action == 5 {
            assert(app.cancel_job(token));
            let new_job = app.submit(owner, 6);
            assert(new_job.slot == token.slot);
        } else { assert(action == 6 && app.close_window(owner)); }
        true
    };
    assert(count == 2 && app.head == 0 && app.tail == 0);
    print("Round robin and cancellation passed");
}

fn host_budget() {
    var app = kgpui::App<bool> { .. };
    let owner = app.open_window(2);
    let ready = app.submit(owner, 1);
    let first = app.schedule(owner, 42, 2);
    assert(app.next_wake(14) == 14);
    for i in 2000 {
        let n = app.advance(42, 1) { work =>
            if i % 2 == 0 {
                assert(work.action == 2 && work.serial > 0);
                let again = app.schedule(owner, 42, 2);
            } else { assert(work.action == 1 && work.token.generation == ready.generation); }
            work.serial != 0
        };
        assert(n == 1);
    }
    assert(app.cancel_job(ready));
    let idle = app.advance(41, 10) { work => true };
    assert(idle == 0 && app.next_wake(41) == 42);
    let n = app.advance(42, 5) { work =>
        if work.serial == 0 {
            assert(app.close_window(owner));
            let replacement = app.open_window(3);
            assert(replacement.slot == owner.slot && replacement.generation != owner.generation);
        }
        false
    };
    assert(n == 2 && app.next_wake(42) == -1);
    app.shutdown();
    print("Host budget, due timer fairness and owner reuse passed");
}

fn visibility_test() {
    var app = kgpui::App<bool> { .. };
    let a = app.open_window(1);
    let b = app.open_window(2);
    assert(app.take_frame(a) && app.take_frame(b));
    app.entries[a.slot].value.input.capture = 4;
    assert(app.visibility(a, kgpui::WindowChange.Minimize));
    assert(app.entries[a.slot].value.input.capture == 0);
    assert(!app.take_frame(a) && app.wait_ms(0) == -1 && app.entries[a.slot].value.repaint);
    assert(app.visibility(a, kgpui::WindowChange.Occlude) && app.visibility(a, kgpui::WindowChange.Restore));
    assert(!app.take_frame(a) && app.wait_ms(0, 1) == 1000);
    let alarm = app.schedule(a, 20, 1);
    assert(app.wait_ms(3) == 17 && app.poll_timer(20).serial == alarm);
    app.set_global(true);
    assert(app.take_frame(b) && app.wait_ms(20) == -1);
    assert(app.visibility(a, kgpui::WindowChange.Expose) && app.wait_ms(20) == 0);
    assert(app.take_frame(a) && !app.take_frame(a) && app.wait_ms(20) == -1);
    assert(app.visibility(a, kgpui::WindowChange.Minimize) && app.visibility(a, kgpui::WindowChange.Expose));
    assert(!app.take_frame(a) && app.close_window(a));
    let fresh = app.open_window(3);
    assert(fresh.slot == a.slot && !app.visibility(a, kgpui::WindowChange.Occlude) && app.take_frame(fresh));
    app.shutdown();
    print("Window exposure, pending invalidations, timers and stale restore passed");
}
