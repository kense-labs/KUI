import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.desktop;
import gfx;

fn shortcut(e: kgpui::Editor&, key: const u8[:]) -> bool {
    desktop::edit(e, gfx::Event { kind: gfx::EVENT_KEY, scancode: gfx::scancode(key) as i32, mods: gfx::MOD_CTRL, down: true, .. })
}
fn main() {
    assert(gfx::open_headless(320, 200));
    defer gfx::close();
    var e = kgpui::Editor { .. };
    assert(e.load_text(""));
    gfx::text_input(true);
    assert(gfx::inject_text("中👩‍💻é"));
    assert(gfx::frame());
    assert(desktop::edit_batch(e, gfx::events()));
    assert(e.text == "中👩‍💻é");
    assert(e.undo() && e.text.len == 0 && e.redo() && e.text == "中👩‍💻é");
    assert(e.utf16_offset(2) == 6 && e.grapheme_offset(2, false) == 1 && e.grapheme_offset(2, true) == 2);
    for i in e.boundaries.len { assert(e.grapheme_offset(e.utf16_offset(i), false) == i); }
    assert(gfx::inject_key("Backspace", true));
    assert(gfx::frame());
    assert(desktop::edit_batch(e, gfx::events()));
    assert(e.text == "中👩‍💻");
    assert(shortcut(e, "A") && shortcut(e, "X"));
    assert(e.text.len == 0 && gfx::clipboard() == "中👩‍💻");
    assert(shortcut(e, "V") && e.text == "中👩‍💻");
    assert(shortcut(e, "Z") && e.text.len == 0);
    print("Headless text and clipboard passed");
}
