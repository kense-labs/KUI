namespace kui;
import kgpui;
import math;
import theme;
struct Switch { id: i64, label: const u8[:], disabled: bool }
fn mount(b: Switch, tree: kgpui::Tree&, parent: i64, label_width: f32 = 0) -> i64 {
    let index = tree.add(parent, b.id, kgpui::Style { .. });
    if index < 0 { return -1; }
    tree.nodes[index].content = kgpui::Size { 54 + label_width, 44 };
    tree.interact(index, !b.disabled, !b.disabled);
    index
}
struct SwitchState { checked: bool, slide: kgpui::Slide = kgpui::Slide { .. }, fade: f32, pulse: i64 = -2000,
    hover: kgpui::Transition = kgpui::Transition { .. }, press: kgpui::Transition = kgpui::Transition { .. },
}
fn feedback(b: Switch, s: SwitchState&, state: kgpui::State, held: bool, now: i64, reduced: bool) {
    let hover = state.hover == b.id && !b.disabled;
    let pressed = (hover && state.capture == b.id) || (state.focus == b.id && held && !b.disabled);
    s.hover.retarget(hover, 5.236 / 0.16, now, reduced);
    s.press.retarget(pressed, 20.14, now, reduced);
}
fn thumb_motion(s: SwitchState, now: i64, reduced: bool) -> kgpui::Sample {
    s.slide.sample(if s.checked { 1.0 } else { 0.0 }, 5.236 / 0.30, now, reduced)
}
fn position(s: SwitchState, now: i64, reduced: bool) -> f32 {
    clamp(s.thumb_motion(now, reduced).value, 0.0, 1.0)
}
fn tint_at(s: SwitchState, now: i64, reduced: bool) -> f32 {
    let target: f32 = if s.checked { 1 } else { 0 };
    if reduced { return target; }
    let x: f32 = (now - s.slide.at) / 1000.0;
    s.fade + (target - s.fade) * kgpui::cubic_out(x / 0.24, 0.22, 0.36)
}
fn animating(s: SwitchState, now: i64, reduced: bool) -> bool {
    !reduced && (s.thumb_motion(now, false).active || now < s.slide.at + 240 || now < s.pulse + 340 ||
        s.hover.transition_sample(5.236 / 0.16, now, false).active || s.press.transition_sample(20.14, now, false).active)
}
fn set_checked(s: SwitchState&, value: bool, now: i64, reduced: bool, external: bool = false) {
    if s.checked == value { return; }
    let current = s.thumb_motion(now, reduced);
    s.fade = s.tint_at(now, reduced);
    s.slide = kgpui::Slide { current.value, current.speed, if reduced { now - 2000 } else { now } };
    if external && !reduced { s.pulse = now; }
    s.checked = value;
}
fn blend(a: kgpui::Color, b: kgpui::Color, t: f32) -> kgpui::Color {
    let u = 1 - t;
    kgpui::Color { round(a.r * u + b.r * t) as u8, round(a.g * u + b.g * t) as u8, round(a.b * u + b.b * t) as u8 }
}
fn paint_switch(b: Switch, n: kgpui::Node, s: SwitchState, t: Theme, input: kgpui::State, scene: kgpui::Scene&, now: i64, reduced: bool) {
    scene.describe_button(n, b.label, false, if s.checked { 1 } else { 0 });
    let r = n.bounds;
    let clip = kgpui::intersection(n.mask, r);
    if clip.w <= 0 || clip.h <= 0 { return; }
    let extra: f32 = if b.disabled || reduced { 0 } else { 5 * clamp(s.press.transition_sample(20.14, now, false).value, 0.0, 1.0) };
    let left = r.x + 8;
    let top = r.y + (r.h - 24) / 2;
    let track = kgpui::Rect { left, top, 42, 24 };
    let progress = s.position(now, reduced);
    let phase = clamp((now - s.pulse) / 340.0, 0.0, 1.0);
    let pulse: f32 = if reduced { 0.0 } else { (2.88 * max(0.0, sin(PI * phase))) as f32 };
    let thumb = kgpui::Rect { left + 3 + progress * (18 - extra) - pulse / 2, top + 3, 18 + extra + pulse, 18 };
    let tint = s.tint_at(now, reduced);
    let muted = if b.disabled { 0.5 } else { 0.0 };
    let hover = clamp(s.hover.transition_sample(5.236 / 0.16, now, reduced).value, 0.0, 1.0);
    let base = blend(t.border, t.foreground, 0.08 * hover);
    let background = blend(blend(base, t.foreground, tint), t.surface, muted);
    let ink = blend(blend(kgpui::gray(255), t.surface, tint), t.surface, muted);
    if input.keyboard && input.focus == b.id {
        scene.draw(n.mask, r, t.foreground, kgpui::Paint.Stroke { 8, 2 });
    }
    scene.draw(clip, track, background, kgpui::Paint.Fill { 12 });
    scene.draw(clip, thumb, ink, kgpui::Paint.Fill { 9 });
    if r.w > 62 {
        let text = kgpui::Rect { left + 54, r.y, r.w - 62, r.h };
        scene.label(kgpui::intersection(text, clip), text, blend(t.foreground, t.surface, muted), b.label);
    }
}
