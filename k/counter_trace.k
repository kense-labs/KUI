import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kui from "./kui";
import std;
fn main() {
    var c = kui::AnimatedCounter { .. };
    c.prefix.append("$"); c.suffix.append(" USD");
    for d in 7 {
        c.decimals = d;
        for i in -256..257 {
            c.value = i / 128.0;
            print(c.description());
        }
        for x in [0.005, 1.005, 2.675, 999.995, 2123456789012.25, 1e-100, 1e100, 1e300] {
            c.value = x;
            print(c.description());
        }
    }
    for i in -101..102 {
        for digit in 10 {
            print(kui::wheel_target(i, digit, true), " ", kui::wheel_target(i, digit, false));
        }
    }
}
