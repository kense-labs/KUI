namespace kui;
import kgpui;
import math;
import theme;
enum Size { Sm, Md, Lg }
enum Variant { Primary, Secondary, Ghost, Danger }
struct Button {
    id:       i64, label: const u8[:], variant: Variant, size: Size,
    disabled: bool, loading: bool,
}
struct Metrics { padding: f32, height: f32 }
fn metrics(size: Size) -> Metrics {
    match size {
        Sm => Metrics { 12, 36 },
        Md => Metrics { 16, 44 },
        Lg => Metrics { 20, 50 },
    }
}
fn mount(b: Button, tree: kgpui::Tree&, parent: i64, label_width: f32 = 0) -> i64 {
    let index = tree.add(parent, b.id, kgpui::Style { .. });
    if index < 0 { return -1; }
    let m = metrics(b.size);
    tree.nodes[index].content = kgpui::Size { 2 * (m.padding + 1) + label_width, m.height };
    tree.interact(index, !b.disabled, !b.disabled && !b.loading);
    tree.nodes[index].cursor_style = if b.disabled || b.loading { kgpui::CursorStyle.Arrow } else { kgpui::CursorStyle.PointingHand };
    index
}

fn face(b: Button, t: Theme, state: kgpui::State) -> kgpui::Face {
    var style = kgpui::Face { t.surface, t.foreground, t.border, 8, state.keyboard && state.focus == b.id, false };
    let hover = state.hover == b.id && !b.disabled && !b.loading;
    let pressed = hover && state.capture == b.id;
    if b.disabled || hover { style.fill = t.muted; }
    if pressed { style.fill = t.border; }
    if b.disabled { style.ink = kgpui::gray(115); }
    match b.variant {
        Primary => {
            style.fill = t.foreground;
            if b.disabled { style.fill = kgpui::gray(if t.surface.r == 0 { 133 } else { 122 }); }
            else if pressed { style.fill = t.secondary; }
            else if hover { style.fill = kgpui::gray(if t.surface.r == 0 { 224 } else { 32 }); }
            style.border = style.fill;
            style.ink = t.surface;
        },
        Ghost => {
            style.transparent = !hover;
            style.border = style.fill;
            if !b.disabled { style.ink = t.secondary; }
        },
        Danger => { if !b.disabled { style.ink = t.danger; } },
        Secondary => {},
    }
    style
}

fn paint_button(b: Button, node: kgpui::Node, label: const u8[:], theme: Theme, state: kgpui::State, scene: kgpui::Scene&) {
    scene.describe_button(node, label, b.loading);
    let style = b.face(theme, state);
    scene.surface(node, style, if b.loading { "" } else { label }, theme.foreground);
    if !b.loading { return; }
    var arc = [kgpui::Point { .. }; 32];
    for i in arc.len {
        let angle = i * (2 * PI / 42);
        arc[i] = kgpui::Point { (5.76 * cos(angle)) as f32, (5.76 * sin(angle)) as f32 };
    }
    scene.path(kgpui::intersection(node.bounds, node.mask), node.bounds, style.ink, arc, 1.6, 0.8);
}
