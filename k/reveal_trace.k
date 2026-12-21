import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kui from "./kui";
fn main() {
    var image = kui::ImageReveal { .. };
    image.init_reveal("Test", 1.6);
    image.begin_reveal(3);
    let statuses = [kui::RevealStatus.Queued, kui::RevealStatus.Generating, kui::RevealStatus.Done, kui::RevealStatus.Error];
    for ms in 2101 {
        if ms == 0 { assert(image.set_progress(3, 0.8, ms)); }
        if ms == 45 { assert(image.set_progress(3, 0.2, ms)); }
        if ms == 88 || ms == 98 { assert(image.set_progress(3, 0.7, ms)); }
        if ms == 357 { assert(image.finish_reveal(3, [0 as u8, 0, 0, 255], 1, 1, ms)); }
        let p = image.reveal_sample(ms);
        let valid = kui::accepts_reveal(3, (ms % 5) as u64, statuses[ms % 4]);
        print(p.value, " ", p.speed, " ", kui::reveal_hash(ms % 32, ms / 32), " ", if p.active { 1 } else { 0 }, " ", if valid { 1 } else { 0 });
    }
}
