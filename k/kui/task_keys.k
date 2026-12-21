namespace kui;
import tasks;
import task_artifacts;
import std;

// A group cursor is -(key+2), -1 is unset, a task cursor is its stable index.
fn group_cursor(key: i64) -> i64 { -key - 2 }
let task_key = 310000;
let task_keys = ["J", "K", "Down", "Up", "Home", "End", "Left", "Right", "Return", "Space", "Escape", "Delete", "Backspace"];
fn task_key_action(b: AgentTasks&, key: i64) -> bool {
    if key == 11 || key == 12 { return b.close_artifact(b.pane); }
    if key == 10 {
        if b.choosing_project { b.choosing_project = false; }
        else if b.composing_task { b.composing_task = false; }
        else { b.mobile_sheet = false; }
        return true;
    }
    if b.loading || b.empty { return false; }
    b.keyboard = true;
    b.reveal_cursor = true;
    if key == 8 || key == 9 {
        if b.cursor < -1 { b.toggle_group(group_cursor(b.cursor)); return true; }
        return b.select_task(b.cursor);
    }
    if key == 6 {
        if b.cursor >= 0 { b.cursor = group_cursor(b.tasks[b.cursor].task_bucket(b.group_by)); }
        else if b.cursor < -1 && !b.is_folded(group_cursor(b.cursor)) { b.toggle_group(group_cursor(b.cursor)); }
        return true;
    }
    if key == 7 {
        if b.cursor >= -1 { return false; }
        let group = group_cursor(b.cursor);
        if b.is_folded(group) { b.toggle_group(group); return true; }
    }
    let rows = key < 2;
    let current = if rows { b.selected } else { b.cursor };
    var items: i64[>..<] = [];
    var pos = 0;
    for g in b.groups {
        if !rows { items.push(group_cursor(g.key)); }
        if !b.is_folded(g.key) { items.append(b.visible[g.start..g.start + g.count]); }
    }
    if items.len == 0 { return false; }
    for i in items.len { if items[i] == current { pos = i; break; } }
    let delta = if key == 1 || key == 3 { -1 } else { 1 };
    let next = if key == 4 { 0 } else if key == 5 { items.len - 1 } else { clamp(pos + delta, 0, items.len - 1) };
    b.cursor = items[next];
    if rows { return b.select_task(b.cursor); }
    if b.cursor >= 0 {
        b.selected = b.cursor;
        b.detail_scroll = 0;
        b.events.push(AgentTasksEvent.SelectTask { b.selected });
    }
    true
}
fn reveal_task_cursor(b: AgentTasks&, height: f32) {
    if !b.reveal_cursor { return; }
    b.reveal_cursor = false;
    var top: f32 = 0;
    for group in b.groups {
        let header = b.cursor == group_cursor(group.key);
        if !header { top += 28; }
        if !header && b.is_folded(group.key) { continue; }
        var found = header;
        if !header {
            for j in group.count {
                if b.cursor == b.visible[group.start + j] { found = true; break; }
                top += 36;
            }
        }
        if found {
            let bottom = top + (if header { 28 } else { 36 });
            b.scroll = min(top, max(b.scroll, bottom - height));
            break;
        }
    }
}
