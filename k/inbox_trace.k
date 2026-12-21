import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kui from "./kui";
import inbox_data;
import std;

fn main() {
    let items = inbox_data::items;
    for seed in 16 {
        var b = kui::AgentInbox { .. };
        b.init_inbox(items);
        var x = seed + 1;
        for tick in 64 {
            x = x * 48271 % 2147483647;
            let op = x % 6;
            if op == 0 || b.visible.len == 0 {
                b.inbox_tab(kui::InboxTab.Done);
                if b.visible.len != 0 { assert(b.reopen_inbox(b.visible[(x / 6) % b.visible.len])); }
                else { b.inbox_tab(kui::InboxTab.Open); }
            } else {
                let index = b.visible[(x / 6) % b.visible.len];
                assert(b.select_inbox(index, false));
                if op == 1 { assert(b.defer_inbox()); }
                else {
                    let approval = if op == 2 { kui::InboxAnswer.Decline } else { kui::InboxAnswer.Approve };
                    assert(b.submit_inbox(items, "　回复 🌿  ", approval));
                }
            }
            print(if b.selected >= 0 { items[b.selected].id } else { "-" });
            for i in b.order { print(items[i].id, " ", b.inbox_text(b.states[i].label)); }
        }
    }
    for seed in 16 {
        var b = kui::AgentInbox { .. };
        b.init_inbox(items);
        var x = seed + 1;
        for tick in 128 {
            x = x * 48271 % 2147483647;
            let i = x / 8;
            let pos = i % b.panes.len;
            let op = x % 8;
            if op == 0 { assert(b.select_inbox(0, false)); }
            else if op == 1 { assert(b.add_inbox_tab()); }
            else if op == 2 || op == 3 { assert(b.close_inbox_tab(pos)); }
            else if op == 4 { assert(b.select_pane(pos)); }
            else { assert(b.open_inbox_file(i % 4)); }
            var line = str(b.active_pane);
            for key in b.panes {
                line.append(" ");
                if key == kui::inbox_task_tab { line.append("task"); }
                else if key == kui::inbox_blank_tab { line.append("blank"); }
                else { let entry = b.catalog[key]; line.append(items[entry.item].info.files[entry.file].name); }
            }
            print(line);
        }
    }
}
