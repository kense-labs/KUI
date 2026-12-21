import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kui from "./kui";
import std;
fn main() {
    var events = kgpui::Emitter<i64, kui::AppShellEvent> { .. };
    var seed = 15485863;
    for trial in 64 {
        var area = kui::WorkArea { .. };
        area.ensure_tab();
        var shell = kui::AppShell { .. };
        for step in 64 {
            seed = (seed * 48271) % 2147483647;
            let op = seed % 14;
            let i = (seed / 14) % area.tabs.len;
            let id = if op == 0 { kui::new_work_tab } else if op < 8 { kui::open_tool + op } else { kui::select_tab + 2 * i + (if op >= 10 { 1 } else { 0 }) };
            area.work_action(shell, events, id);
            var tools: u8[>..] = [];
            for tool in area.tabs { tools.push(('0' + tool) as u8); }
            print(area.active, " ", if shell.panel_open { 1 } else { 0 }, " ", tools);
        }
    }
}
