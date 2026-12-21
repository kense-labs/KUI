namespace kui;
import kgpui;
import glyph_data;
import std;
import math;

fn sample_stroke(lines: Span, line: i64, j: i64) -> kgpui::Point {
    if line >= lines.count { return kgpui::Point { 12, 12 }; }
    let span = paths[lines.start + line];
    let at = j * (span.count - 1);
    let a = points[span.start + at / 40];
    let b = points[span.start + (at + 39) / 40];
    let f: f32 = (at % 40) / 40.0;
    kgpui::Point { a.x + (b.x - a.x) * f, a.y + (b.y - a.y) * f }
}
fn draw_glyph(scene: kgpui::Scene&, mask: kgpui::Rect, box: kgpui::Rect, ink: kgpui::Color, from: Glyph, to: Glyph, progress: f32) {
    let side = min(box.w, box.h);
    if side <= 0 || !is_finite(progress) { return; }
    let a = from.strokes();
    let b = to.strokes();
    let t = clamp(progress, 0.0, 1.0);
    var line = [kgpui::Point { .. }; 41];
    for i in max(a.count, b.count) {
        if (t == 0 && i >= a.count) || (t == 1 && i >= b.count) { continue; }
        for j in line.len {
            let x = sample_stroke(a, i, j);
            let y = sample_stroke(b, i, j);
            line[j] = kgpui::Point { (x.x + (y.x - x.x) * t - 12) * side / 24, (x.y + (y.y - x.y) * t - 12) * side / 24 };
        }
        scene.path(mask, box, ink, line, max(1.25, side / 14.0));
    }
}
fn icon(g: Glyph, scene: kgpui::Scene&, mask: kgpui::Rect, box: kgpui::Rect, ink: kgpui::Color) {
    draw_glyph(scene, mask, box, ink, g, g, 0);
}
