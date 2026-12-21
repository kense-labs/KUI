namespace reveal_demo;
import std;
import kui;
import kgpui;

// A deterministic local job. The first attempt fails. The retry succeeds.
let viewport = kgpui::Rect { 0, 0, 352, 232 };
root struct Job {
    data: u8[>..<], w: i64, h: i64, next: i64, finished: bool,
}
fn paint_job(job: Job&, s: kui::ImageReveal&, scene: kgpui::Scene&, attempt: i64, time: i64, reduced: bool) -> kgpui::Rect {
    if job.data.len == 0 {
        let w, h, ok = kgpui::decode_png(job.data, embed_file("../apps/story/src/family_story/forms/sample-0.png"));
        assert(ok);
        job.w = w;
        job.h = h;
        s.init_reveal("Studio", 1.6, 24);
    }
    let run = attempt as u64;
    if s.run != run {
        s.begin_reveal(run);
        job.next = 0;
        job.finished = false;
        if attempt > 1 { assert(!s.fail_reveal(run - 1, "Stale")); }
    }
    while job.next < 6 && !job.finished {
        let i = job.next;
        let at = 200 + i * 180;
        if time < at { break; }
        if i == 0 { assert(s.set_preview(run, job.data, job.w, job.h)); }
        if i == 3 && attempt == 1 {
            assert(s.fail_reveal(run, "Preview interrupted"));
            job.finished = true;
            break;
        }
        assert(s.set_progress(run, (i + 1) / 7.0, at, reduced));
        job.next++;
    }
    if !job.finished && time >= 1280 {
        assert(s.finish_reveal(run, job.data, job.w, job.h, 1280, reduced));
        job.finished = true;
    }
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { inset_x: 16, inset_y: 16, .. });
    let image = tree.add(root, 2, s.reveal_style());
    tree.layout(viewport);
    let bounds = tree.nodes[image].bounds;
    assert(bounds.w == 320 && bounds.h == 200);
    scene.reset();
    let theme = kui::theme(false);
    scene.draw(viewport, viewport, theme.surface, kgpui::Paint.Fill { 0 });
    assert(s.paint_reveal(scene, bounds, viewport, theme, 9, time, reduced));
    kui::retry_rect(bounds)
}
