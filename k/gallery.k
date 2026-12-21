namespace gallery;
import std;
import kgpui;
import kui;

struct Model { count: i64, mode: kui::SwitchState = kui::SwitchState { .. } }
let mode = kui::Switch { 2, "Dark mode", false };

let buttons = [
    kui::Button { 1, "Count", kui::Variant.Primary, kui::Size.Lg, false, false },
    kui::Button { 3, "Reset", kui::Variant.Danger, kui::Size.Sm, false, false },
    kui::Button { 4, "Unavailable", kui::Variant.Secondary, kui::Size.Md, true, false },
    kui::Button { 5, "Loading...", kui::Variant.Ghost, kui::Size.Md, false, true },
];

fn build(tree: kgpui::Tree&) {
    let root = tree.add(-1, 100, kgpui::Style { gap: 16, inset_x: 40, inset_y: 36, scroll: true, .. });
    for b in buttons {
        let index = b.mount(tree, root);
        assert(index == b.id);
        if b.id == 1 { let control = mode.mount(tree, root); assert(control == mode.id); }
    }
}

fn apply(model: Model&, action: i64, now: i64, reduced: bool) {
    if action == 1 { model.count++; }
    if action == 2 { let checked = !model.mode.checked; model.mode.set_checked(checked, now, reduced); }
    if action == 3 { model.count = 0; }
}

fn paint(tree: kgpui::Tree&, state: kgpui::State, model: Model, scene: kgpui::Scene&, now: i64, reduced: bool) {
    scene.reset();
    let theme = kui::theme(model.mode.checked);
    let viewport = tree.nodes[0].bounds;
    scene.draw(viewport, viewport, theme.surface, kgpui::Paint.Fill { 0 });
    let counter = str("Clicks  ", model.count);
    for i in buttons.len {
        let b = buttons[i];
        b.paint_button(tree.nodes[b.id], if i == 0 { counter } else { b.label }, theme, state, scene);
        if b.id == 1 { mode.paint_switch(tree.nodes[mode.id], model.mode, theme, state, scene, now, reduced); }
    }
}

// One outstanding switch animation wake per window. Pointer input can
// repaint before the deadline or stop an animation under reduced motion.
fn animation(app: kgpui::App<bool>&, owner: kgpui::Entity<kgpui::Window>, serial: i64&, active: bool, now: i64) {
    if serial > 0 && !active {
        let removed = app.cancel_timer(serial);
        serial = 0;
    }
    if active && serial == 0 { serial = app.schedule(owner, now + 1, mode.id); }
}
