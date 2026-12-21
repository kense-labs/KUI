import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kui from "./kui";

fn main() {
    check_presets();
    let desktop = kgpui::Rect { 0, 0, 1200, 640 };
    for dx in [-1000, -160, -80, -52, -1, 0, 1, 80, 108, 160, 1000] {
        var s = kui::AppShell { .. };
        let f = s.shell_frame(desktop, true, 0, true);
        assert(s.start_resize(f, 1, 272));
        s.drag_shell(272 + dx);
        assert(s.start_resize(f, 2, 840));
        s.drag_shell(840 + dx);
        s.drag = 0;
        for w in [320.0, 679.75, 680, 680.25, 859.75, 860, 860.25, 1200] {
            for flags in 8 {
                s.collapsed = (flags & 1) != 0;
                s.panel_open = (flags & 2) != 0;
                let available = (flags & 4) != 0;
                let g = s.shell_frame(kgpui::Rect { 0, 0, w as f32, 640 }, available, 1, true);
                print(s.side, " ", s.panel, " ", s.sidebar.target, " ", s.inspector.target, " ", if g.compact { 0 } else { 1 }, " ", if g.right { 1 } else { 0 });
            }
        }
    }
}

fn check_presets() {
    var scene = kgpui::Scene { .. };
    var targets: kui::ShellTarget[>..<] = [];
    for preset in [kui::AppShellPreset.Chat, kui::AppShellPreset.Agent, kui::AppShellPreset.Settings, kui::AppShellPreset.Issues, kui::AppShellPreset.Crm] {
        let config = preset.preset();
        for flags in 8 {
            let zh = (flags & 1) != 0;
            let drawer = (flags & 2) != 0;
            let t = kui::theme((flags & 4) != 0);
            let v = kgpui::Rect { 0, 0, if drawer { 390 } else { 1100 }, 640 };
            var s = kui::AppShell { mobile: drawer, work: config.work, panel_open: config.work, .. };
            let f = s.shell_frame(v, true, 0, true);
            scene.reset(); targets.clear();
            s.shell_background(f, scene, t);
            s.shell_chrome(f, config, scene, targets, t, zh);
            var count = 0;
            for button in scene.buttons {
                if button.id < 10 || button.id >= kui::workspace_menu { continue; }
                let i = button.id - 10;
                let item = config.items[i];
                let expected = if zh { item.zh } else { item.label };
                assert(scene.bytes[button.start..button.start + button.length] == expected);
                count++;
            }
            assert(count == config.items.len);
            for hit in targets {
                if hit.id < 10 || hit.id >= kui::workspace_menu { continue; }
                let r = hit.rect;
                assert(kui::shell_hit(targets, r.x + r.w / 2, r.y + r.h / 2) == hit.id);
            }
        }
    }
}
