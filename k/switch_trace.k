import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kui from "./kui";
fn main() {
    var s = kui::SwitchState { .. };
    for now in 2101 {
        if now == 0 || now == 70 || now == 137 || now == 426 {
            s.set_checked(!s.checked, now, false);
        }
        let p = s.thumb_motion(now, false);
        print(p.value, " ", p.speed, " ", s.tint_at(now, false), " ", if p.active { 1 } else { 0 });
    }
}
