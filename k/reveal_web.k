import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.browser;
import kui from "./kui";
import reveal_demo;
import std;
import os;

fn main() {
    let argv = args();
    let attempt, ok = parse_int(argv[1]);
    let time, valid = parse_int(argv[2]);
    assert(ok && valid && attempt >= 1 && time >= 0);
    var s = kui::ImageReveal { version: attempt * 10000 + time, .. };
    var job = reveal_demo::Job { .. };
    var scene = kgpui::Scene { .. };
    let retry = reveal_demo::paint_job(job, s, scene, attempt, time, argv[3] == "1");
    let status = match s.status { Queued => "Queued", Generating => "Generating image", Done => "Image ready", Error => "Generation failed" };
    print(retry.x, " ", retry.y, " ", retry.w, " ", retry.h, " ", status);
    browser::present(scene);
}
