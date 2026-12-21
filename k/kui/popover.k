namespace kui;
import kgpui;

struct Popover { trigger: i64, panel: i64, initial: i64 }
fn expanded(p: Popover, tree: kgpui::Tree&) -> bool { !tree.nodes[p.panel].hidden }
fn toggle(p: Popover, tree: kgpui::Tree&, state: kgpui::State&) {
    let open = !p.expanded(tree);
    tree.nodes[p.panel].hidden = !open;
    let viewport = tree.nodes[0].bounds;
    tree.layout(viewport);
    let target = if open { p.initial } else { p.trigger };
    state = kgpui::State { focus: tree.nodes[target].id, keyboard: state.keyboard, .. };
    tree.reveal(state.focus);
}
// A nonmodal outside press dismisses the panel and continues to the
// underlying target. Escape and explicit close restore the trigger.
fn handle(p: Popover, tree: kgpui::Tree&, state: kgpui::State&, event: kgpui::Input, escape: bool) -> i64 {
    if p.expanded(tree) {
        if escape { state.keyboard = true; p.toggle(tree, state); return 0; }
        if event.cancel || (event.down && !kgpui::inside(tree.nodes[p.panel].bounds, event.x, event.y)
            && !kgpui::inside(tree.nodes[p.trigger].bounds, event.x, event.y)) {
            p.toggle(tree, state);
        }
    }
    let id = kgpui::dispatch(state, tree.targets, event);
    if id == tree.nodes[p.trigger].id { p.toggle(tree, state); return 0; }
    id
}
