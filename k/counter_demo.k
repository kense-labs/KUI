namespace counter_demo;
import kgpui;
import kui;
let viewport = kgpui::Rect { 0, 0, 352, 112 };
let values = [999.99, 1000.0, -5.25, 2123456.75];
fn draw(c: kui::AnimatedCounter&, scene: kgpui::Scene&, metrics: kui::CounterMetrics, now: i64, reduced: bool) -> bool {
    scene.draw(viewport, viewport, kgpui::gray(255), kgpui::Paint.Fill { 0 });
    c.paint_counter(scene, kgpui::Rect { 24, 20, 316, 80 }, viewport, metrics, kui::theme(false), now, reduced)
}
