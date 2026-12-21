import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.browser;
import kui from "./kui";
import counter_demo;
import os;
import std;
fn number(s: const u8[:]) -> i64 {
    let n, ok = parse_int(s);
    assert(ok && n >= 0);
    n
}
fn main() {
    let argv = args();
    let now = number(argv[1]);
    let reduced = argv[2] == "1";
    let metrics = kui::CounterMetrics { number(argv[3]) / 64.0, number(argv[4]) / 64.0, number(argv[5]) / 64.0, number(argv[6]) / 64.0, number(argv[7]) / 64.0, 0, number(argv[8]) / 64.0 };
    var index = number(argv[9]);
    var c = kui::AnimatedCounter { value: counter_demo::values[index], decimals: 2, animate_on_view: argv[10] == "1", .. };
    c.label.append("Balance"); c.prefix.append("$");
    c.observe_counter(1, 0, reduced);
    for i in 11..argv.len {
        index = (index + 1) % counter_demo::values.len;
        c.set_value(counter_demo::values[index], number(argv[i]), reduced);
    }
    var scene = kgpui::Scene { .. };
    let active = counter_demo::draw(c, scene, metrics, now, reduced);
    print(if active { 1 } else { 0 }, " ", index, " ", c.description());
    browser::present(scene);
}
