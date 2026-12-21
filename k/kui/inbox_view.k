namespace kui;
import inbox;
import shell;
import shell_menu;
import kgpui;
import std;

let inbox_controls = 700000;
let inbox_reply = 700020;
let inbox_option = 701000;
let inbox_row = 702000;
let inbox_file = 704000;
let inbox_back_task = 700026;
let inbox_search = 700025;
let inbox_cell = 800000;
let inbox_sort = 707000;
let inbox_quick_close = 707001;
let inbox_tabs = 710000;
let inbox_suggested = 706000;
let inbox_add_tab = inbox_controls + 24;
let inbox_check = 705000;
let inbox_suggestion = 703000;
let inbox_keys = ["Left", "Right", "Down", "Up", "Home", "End", "Return", "A", "D", "L", "U", "Escape", "J", "K", "1", "2", "3", "4", "5", "6"];
fn inbox_action(b: AgentInbox&, items: const InboxItem[:], id: i64, text: const u8[:] = "", separate: bool = false) -> bool {
    if b.empty || b.loading { return false; }
    if id == inbox_back_task && !separate && !b.task_pane { return false; }
    if id == inbox_back_task || id >= inbox_file || id == inbox_controls + 22 || id == inbox_controls + 23 || id == inbox_add_tab {
        if b.selected < 0 || b.selected >= items.len { return false; }
        if id == inbox_back_task || id == inbox_controls + 23 { b.ensure_task_tab(); let pos = b.pane_position(inbox_task_tab); return b.select_pane(pos); }
        if !separate && !b.task_pane { return false; }
        if id == inbox_controls + 22 { b.task_pane = false; return true; }
        if id == inbox_add_tab { return b.add_inbox_tab(); }
        let pane = b.panes[b.active_pane];
        if id >= inbox_cell || id == inbox_sort || id == inbox_quick_close {
            if pane < 0 { return false; }
            let entry = b.catalog[pane];
            let file = items[entry.item].info.files[entry.file];
            let cell = id - inbox_cell;
            if file.columns <= 0 || (id >= inbox_cell && cell >= file.cells.len - file.columns) { return false; }
            if file.kind == InboxArtifactKind.Sheet && cell >= 0 { b.sheet_cell = cell; return true; }
            if file.kind != InboxArtifactKind.Folder { return false; }
            if id == inbox_sort { b.ascending = !b.ascending; return true; }
            if id == inbox_quick_close { b.quick_row = -1; return true; }
            if cell % file.columns != 0 { return false; }
            let row = cell / file.columns + 1;
            b.quick_row = if b.quick_file == pane && b.quick_row == row { -1 } else { row };
            b.quick_file = pane;
            return true;
        }
        if id >= inbox_tabs {
            let pos = (id - inbox_tabs) / 2;
            if id % 2 == 1 { return b.close_inbox_tab(pos); }
            return b.select_pane(pos);
        }
        let key = b.panes[b.active_pane];
        if id >= inbox_suggested { return key == inbox_blank_tab && b.open_inbox_file(id - inbox_suggested); }
        if id >= inbox_check {
            if key < 0 { return false; }
            let entry = b.catalog[key];
            let file = items[entry.item].info.files[entry.file];
            let step = id - inbox_check;
            if step >= file.checklist.len { return false; }
            let at = file.offset + step;
            b.checks[at] = !b.checks[at];
            b.events.push(AgentInboxEvent.ArtifactChanged { entry.item, entry.file, step, b.checks[at] });
            return true;
        }
        let files = items[b.selected].info.files;
        if key != inbox_task_tab || id - inbox_file >= files.len { return false; }
        let index = b.catalog_index(items, files[id - inbox_file].name);
        return b.open_inbox_file(index);
    }
    if !separate && b.task_pane && (id >= inbox_suggestion || (id >= inbox_controls + 6 && id <= inbox_controls + 9) || (id >= inbox_controls + 14 && id < inbox_row)) { return false; }
    if id >= inbox_suggestion {
        if !b.inbox_ready() || id - inbox_suggestion >= items[b.selected].suggestions.len { return false; }
        b.suggestion = id - inbox_suggestion;
        return true;
    }
    if id >= inbox_row { return b.select_inbox(id - inbox_row, true); }
    let key = id - inbox_controls;
    if key == 0 || key == 1 { b.inbox_tab(if key == 0 { InboxTab.Open } else { InboxTab.Done }); return true; }
    if key == 2 || key == 3 || key == 12 || key == 13 { return b.step_inbox(key == 2 || key == 12); }
    if key == 4 || key == 5 {
        if b.visible.len == 0 { return false; }
        return b.select_inbox(b.visible[if key == 4 { 0 } else { b.visible.len - 1 }], b.mobile);
    }
    if key == 9 { return b.defer_inbox(); }
    if key == 10 { return b.reopen_inbox(if b.last_sent >= 0 { b.last_sent } else { b.selected }); }
    if key == 11 { b.mobile = false; return true; }
    if key == 21 { return b.reopen_inbox(b.selected); }
    if !b.inbox_ready() { return false; }
    let item = items[b.selected];
    if key == 6 { return b.submit_inbox(items, text); }
    if key == 7 || key == 8 {
        if item.kind != InboxItemKind.Approval { return false; }
        return b.submit_inbox(items, text, if key == 7 { InboxAnswer.Approve } else { InboxAnswer.Decline });
    }
    let index = if id >= inbox_option { id - inbox_option } else { key - 14 };
    if index < 0 || index >= item.options.len { return false; }
    b.states[b.selected].chosen = index;
    true
}
// The registry measures the page after the sidebar and work area have been allocated.
fn inbox_list_width(width: i64) -> i64 {
    if width < 620 { return 0; }
    if width < 740 { return 268; }
    320
}
fn inbox_separate(f: ShellFrame) -> bool { f.panel.w >= 152 }
fn scroll_inbox(b: AgentInbox&, f: ShellFrame, x: f32, dy: f32) {
    let width = inbox_list_width(f.page.w as! i64);
    let separate = inbox_separate(f);
    if separate && x >= f.panel.x { b.inspector_scroll = max(0.0, b.inspector_scroll + dy); return; }
    if x < f.page.x || x >= f.page.x + f.page.w { return; }
    let reading = if width == 0 { b.mobile } else { x >= f.page.x + width };
    if !reading { b.scroll += dy; }
    else if !separate && b.task_pane { b.inspector_scroll = max(0.0, b.inspector_scroll + dy); }
    else { b.detail_scroll = max(0.0, b.detail_scroll + dy); }
}
fn paint_inbox(b: AgentInbox&, items: const InboxItem[:], f: ShellFrame, scene: kgpui::Scene&, targets: ShellTarget[>..<]&, t: Theme) {
    let page = f.page;
    let width = inbox_list_width(page.w as! i64);
    let narrow = width == 0;
    let separate = inbox_separate(f);
    let list = kgpui::Rect { page.x, page.y, if narrow { page.w } else { width }, page.h };
    let left = list.x + 16;
    let top = list.y + 50;
    let done = b.tab == InboxTab.Done;
    if !narrow || !b.mobile || b.selected < 0 {
        scene.shell_control(targets, list, kgpui::Rect { left, top, 78, 32 }, inbox_controls, "Open", t, if done { 0 } else { 1 });
        scene.shell_control(targets, list, kgpui::Rect { left + 82, top, 68, 32 }, inbox_controls + 1, "Done", t, if done { 1 } else { 0 });
        if b.last_sent >= 0 { scene.shell_control(targets, list, kgpui::Rect { left + 158, top, 74, 32 }, inbox_controls + 10, "Undo", t); }
        if b.visible.len == 0 || b.loading { scene.shell_label(list, kgpui::Rect { left, top + 54, list.w - 32, 32 }, t.secondary, if b.loading { "Loading inbox..." } else if done { "No completed items" } else { "All caught up" }); }
        let region = kgpui::Rect { list.x, top + 46, list.w, max(0.0, list.h - 100) };
        if b.reveal {
            let pos = b.inbox_position();
            if pos >= 0 { b.scroll = min((66 * pos) as f32, max(b.scroll, 66 * (pos + 1) - region.h)); }
            b.reveal = false;
        }
        b.scroll = clamp(b.scroll, 0.0, max(0.0, 66 * b.visible.len - region.h));
        for j in b.visible.len {
            if b.loading { break; }
            let index = b.visible[j];
            let item = items[index];
            let y = region.y + 66 * j - b.scroll;
            if y >= region.y + region.h { break; }
            if y + 60 <= region.y { continue; }
            let row = kgpui::Rect { left, y, list.w - 32, 60 };
            if b.selected == index { scene.draw(region, row, t.border, kgpui::Paint.Fill { 8 }); }
            scene.shell_button(targets, inbox_row + index, kgpui::intersection(region, row), item.question, if b.selected == index { 1 } else { 0 });
            scene.shell_label(region, kgpui::Rect { left + 10, y + 3, row.w - 20, 28 }, t.foreground, item.question, 13, true);
            scene.shell_label(region, kgpui::Rect { left + 10, y + 30, row.w - 20, 24 }, t.secondary, str(item.task, "    ", item.at_short), 12, true);
            if b.states[index].unread { scene.draw(region, kgpui::Rect { left + row.w - 10, y + 42, 5, 5 }, t.foreground, kgpui::Paint.Ellipse); }
        }
    }
    if b.selected < 0 || b.loading || b.empty { return; }
    if !narrow || b.mobile {
        let reading = if narrow { page } else { kgpui::Rect { page.x + list.w, page.y, page.w - list.w, page.h } };
        b.paint_inbox_pane(items, scene, targets, t, reading, narrow, !separate && b.task_pane, false);
    }
    if separate { b.paint_inbox_pane(items, scene, targets, t, f.panel, false, true, true); }
}
fn paint_inbox_pane(b: AgentInbox&, items: const InboxItem[:], scene: kgpui::Scene&, targets: ShellTarget[>..<]&, t: Theme, p: kgpui::Rect, narrow: bool, inspector: bool, separate: bool) {
    let done = b.tab == InboxTab.Done;
    let x = p.x + 16;
    let w = p.w - 32;
    if w < 120 { return; }
    scene.draw(p, p, t.surface, kgpui::Paint.Fill { 10 });
    let item = items[b.selected];
    let state = b.states[b.selected];
    var y = p.y + 50;
    if narrow { scene.shell_control(targets, p, kgpui::Rect { x, y, w, 30 }, inbox_controls + 11, "Back to inbox", t); y += 38; }
    if inspector { b.paint_inbox_tabs(items, scene, targets, p, x, y, w, t); y += 36; }
    let clip = kgpui::Rect { p.x, y, p.w, max(0.0, p.h + p.y - y - 6) };
    var offset = if inspector { b.inspector_scroll } else { b.detail_scroll };
    if offset > 0 {
        var probe = kgpui::Scene { .. };
        var hits: ShellTarget[>..<] = [];
        let height = probe.inbox_content(hits, kgpui::Rect { .. }, t, b, items, item, state, x, 0, w, done, inspector, separate);
        offset = min(offset, max(0.0, height - clip.h));
        if inspector { b.inspector_scroll = offset; } else { b.detail_scroll = offset; }
    }
    let bottom = scene.inbox_content(targets, clip, t, b, items, item, state, x, y - offset, w, done, inspector, separate);
}
fn inbox_content(scene: kgpui::Scene&, targets: ShellTarget[>..<]&, p: kgpui::Rect, t: Theme, b: AgentInbox&, items: const InboxItem[:], item: InboxItem, state: InboxState, x: f32, top: f32, w: f32, done: bool, inspector: bool, separate: bool) -> f32 {
    if inspector { return scene.inbox_info(targets, p, t, b, items, item, x, top, w, separate); }
    var y = top;
    scene.shell_label(p, kgpui::Rect { x, y, w - 94, 26 }, t.secondary, item.task, 13, true);
    scene.shell_control(targets, p, kgpui::Rect { x + w - 90, y, 90, 26 }, inbox_controls + 23, "View task", t);
    y += 28;
    y = scene.inbox_paragraph(p, x, y, w, item.question, t.foreground, 15) + 12;
    if done {
        scene.shell_label(p, kgpui::Rect { x, y, w, 26 }, t.secondary, "Your answer", 13);
        y = scene.inbox_paragraph(p, x, y + 28, w, b.inbox_text(state.label), t.foreground, 14) + 12;
        scene.shell_control(targets, p, kgpui::Rect { x, y, 100, 34 }, inbox_controls + 21, "Reopen", t);
        return y + 42;
    }
    y = scene.inbox_paragraph(p, x, y, w, item.context, t.secondary, 12) + 10;
    let preview = item.kind == InboxItemKind.Pick && item.options.len > 0;
    let columns = if preview { max(1, min(item.options.len, ((w + 6) / 100) as! i64)) } else { 1 };
    let width = (w + 6) / columns - 6;
    for i in item.options.len {
        let option = item.options[i];
        let selected = state.chosen == i;
        let left = x + (width + 6) * (i % columns);
        let height = if preview { 114 } else { 30 };
        let r = kgpui::Rect { left, y, width, height };
        let hit = kgpui::intersection(p, r);
        if hit.w > 0 && hit.h > 0 {
            scene.shell_button(targets, inbox_option + i, hit, option.title, if selected { 1 } else { 0 });
            if selected { scene.draw(p, r, t.border, kgpui::Paint.Fill { 8 }); }
            if preview { scene.inbox_preview(p, t, left + 4, y + 4, width - 8, option.wireframe); }
            let badge = option.recommended && !preview && width >= 220;
            scene.shell_label(p, kgpui::Rect { left + 6, y + height - 30, width - (if badge { 106 } else { 10 }), 30 }, t.foreground, option.title, if preview { 12 } else { 13 });
            if badge { scene.shell_label(p, kgpui::Rect { left + width - 96, y, 94, 30 }, t.secondary, "Recommended", 12); }
        }
        if (i + 1) % columns == 0 || i + 1 == item.options.len { y += height + 4; }
    }
    if state.chosen >= 0 && state.chosen < item.options.len {
        let option = item.options[state.chosen];
        if option.recommended && (preview || width < 220) { scene.shell_label(p, kgpui::Rect { x, y, w, 22 }, t.secondary, "Recommended", 12); y += 22; }
        y = scene.inbox_paragraph(p, x, y, w, option.summary, t.foreground, 12) + 4;
        if option.pros.len > 0 { y = scene.inbox_paragraph(p, x, y, w, str("+  ", option.pros), t.secondary, 12) + 4; }
        if option.cons.len > 0 { y = scene.inbox_paragraph(p, x, y, w, str("−  ", option.cons), t.secondary, 12) + 4; }
    }
    for fact in item.facts {
        y = scene.inbox_paragraph(p, x, y, w, str(fact.label, "   ", fact.value), t.secondary, 12) + 4;
    }
    for i in item.suggestions.len {
        scene.shell_control(targets, p, kgpui::Rect { x, y, w, 28 }, inbox_suggestion + i, item.suggestions[i], t);
        y += 32;
    }
    y += 8;
    let box = kgpui::intersection(p, kgpui::Rect { x, y, w, 34 });
    if box.w > 0 && box.h > 0 { targets.push(ShellTarget { inbox_reply, box }); }
    y += 42;
    if item.kind == InboxItemKind.Approval {
        scene.shell_control(targets, p, kgpui::Rect { x, y, 84, 32 }, inbox_controls + 7, "Approve", t);
        scene.shell_control(targets, p, kgpui::Rect { x + 88, y, 80, 32 }, inbox_controls + 8, "Decline", t);
    } else { scene.shell_control(targets, p, kgpui::Rect { x, y, 96, 32 }, inbox_controls + 6, "Send", t); }
    scene.shell_control(targets, p, kgpui::Rect { x + w - 70, y, 70, 32 }, inbox_controls + 9, "Later", t);
    y + 40
}
fn inbox_paragraph(scene: kgpui::Scene&, clip: kgpui::Rect, x: f32, y: f32, w: f32, text: const u8[:], ink: kgpui::Color, size: f32) -> f32 {
    if text.len == 0 { return y; }
    var e = kgpui::Editor { .. };
    assert(e.load_text(text));
    var edges: f32[>..<] = [];
    for i in e.boundaries.len - 1 { edges.push(0); edges.push(if e.text[e.boundaries[i]] < 128 { size * 0.56 } else { size }); }
    var lines: kgpui::TextLine[>..<] = [];
    assert(e.plan_rows(edges, w, lines));
    for i in lines.len {
        let row = lines[i];
        scene.shell_label(clip, kgpui::Rect { x, y + i * (size + 6), w, size + 6 }, ink, e.text[e.boundaries[row.start]..e.boundaries[row.end]], size);
    }
    y + lines.len * (size + 6)
}

fn inbox_info(scene: kgpui::Scene&, targets: ShellTarget[>..<]&, p: kgpui::Rect, t: Theme, b: AgentInbox&, items: const InboxItem[:], item: InboxItem, x: f32, top: f32, w: f32, separate: bool) -> f32 {
    var y = top;
    if !separate { scene.shell_control(targets, p, kgpui::Rect { x, y, w, 30 }, inbox_controls + 22, "Back to question", t); y += 42; }
    let info = item.info;
    let key = b.panes[b.active_pane];
    if key == inbox_blank_tab {
        scene.shell_label(p, kgpui::Rect { x, y, w, 28 }, t.foreground, "Suggested artifacts", 14);
        y += 34;
        for i in b.catalog.len {
            let entry = b.catalog[i];
            let file = items[entry.item].info.files[entry.file];
            scene.shell_control(targets, p, kgpui::Rect { x, y, w, 30 }, inbox_suggested + i, file.name, t);
            y += 34;
        }
        return y;
    }
    if key == inbox_task_tab {
        scene.shell_label(p, kgpui::Rect { x, y, w, 28 }, t.foreground, item.task, 16, true);
        scene.shell_label(p, kgpui::Rect { x, y + 30, w, 22 }, t.secondary, str(info.project, "   ", info.started), 12);
        y = scene.inbox_paragraph(p, x, y + 62, w, info.goal, t.foreground, 13) + 12;
        scene.shell_label(p, kgpui::Rect { x, y, w, 24 }, t.secondary, info.status, 12);
        y += 28;
        for step in info.steps {
            let label = match step.state { Done => "Done", WaitingOnYou => "Waiting", RunningNow => "Running", Later => "Later" };
            scene.shell_label(p, kgpui::Rect { x, y, 60, 26 }, t.secondary, label, 12);
            scene.shell_label(p, kgpui::Rect { x + 60, y, w - 60, 26 }, t.foreground, step.label, 12);
            y += 28;
        }
        y += 10;
        for i in info.files.len {
            scene.shell_control(targets, p, kgpui::Rect { x, y, w, 30 }, inbox_file + i, info.files[i].name, t);
            y += 34;
        }
        return y + 8;
    }
    let entry = b.catalog[key]; let file = items[entry.item].info.files[entry.file];
    scene.shell_control(targets, p, kgpui::Rect { x, y, w, 30 }, inbox_back_task, "Back to task", t);
    y += 40;
    scene.shell_label(p, kgpui::Rect { x, y, w, 26 }, t.foreground, file.name, 14);
    scene.shell_label(p, kgpui::Rect { x, y + 26, w, 22 }, t.secondary, file.updated, 12);
    y += 58;
    if file.columns > 0 {
        let folder = file.kind == InboxArtifactKind.Folder;
        let rows = file.cells.len / file.columns;
        var order: i64[>..<] = [];
        if folder {
            file.folder_order(b.ascending, order);
            let sort_width = min(104.0, w * 0.45);
            let field = kgpui::intersection(p, kgpui::Rect { x, y, w - sort_width - 6, 30 });
            if field.w > 0 && field.h > 0 { targets.push(ShellTarget { inbox_search, field }); }
            scene.shell_control(targets, p, kgpui::Rect { x + w - sort_width, y, sort_width, 30 }, inbox_sort, if b.ascending { "Name A–Z" } else { "Name Z–A" }, t);
            y += 34;
        } else if rows > 1 {
            let cell = clamp(b.sheet_cell, 0, (rows - 1) * file.columns - 1);
            scene.shell_label(p, kgpui::Rect { x, y, w, 28 }, t.foreground, str(sheet_ref(cell, file.columns), "     ", file.cells[file.columns + cell]), 13);
            y += 32;
        }
        let width = (w - 12) / file.columns;
        for i in rows {
            let row = if folder && i > 0 { order[i - 1] } else { i };
            let base = row * file.columns;
            if folder && i > 0 && !shell_matches(file.cells[base], b.folder_query) { continue; }
            let line = kgpui::Rect { x, y, w, 28 };
            let selected = folder && i > 0 && b.quick_row == row && b.quick_file == key;
            if i == 0 || selected { scene.draw(p, line, t.muted, kgpui::Paint.Fill { 6 }); }
            if folder && i > 0 { scene.shell_button(targets, inbox_cell + base - file.columns, kgpui::intersection(p, line), file.cells[base], if selected { 1 } else { 0 }); }
            for col in file.columns {
                let box = kgpui::Rect { x + 6 + col * width, y, width, 28 };
                let text = file.cells[base + col];
                if !folder && i > 0 {
                    let cell = base + col - file.columns;
                    let active = b.sheet_cell == cell;
                    if active { scene.draw(p, box, t.border, kgpui::Paint.Fill { 4 }); }
                    scene.shell_button(targets, inbox_cell + cell, kgpui::intersection(p, box), str(sheet_ref(cell, file.columns), " ", text), if active { 1 } else { 0 });
                }
                scene.shell_label(p, box, if row == 0 { t.secondary } else { t.foreground }, text, 12);
            }
            y += 28;
            scene.draw(p, kgpui::Rect { x, y, w, 1 }, t.border, kgpui::Paint.Fill { 0 });
        }
        if folder {
            if b.quick_file == key && b.quick_row > 0 && b.quick_row < rows {
                scene.shell_label(p, kgpui::Rect { x, y + 4, w, 28 }, t.foreground, str("Quick Look · ", file.cells[b.quick_row * file.columns]), 13);
                scene.shell_control(targets, p, kgpui::Rect { x, y + 36, w, 28 }, inbox_quick_close, "Close Quick Look", t);
                y += 68;
            }
        } else {
            let count, sum = file.sheet_totals();
            var total = str("Count ", count, "     Sum ");
            format_flt(total, sum, 0);
            scene.shell_label(p, kgpui::Rect { x, y + 4, w, 28 }, t.secondary, total, 12);
            y += 34;
        }
    } else {
        y = scene.inbox_paragraph(p, x, y, w, file.title, t.foreground, 14) + 10;
        y = scene.inbox_paragraph(p, x, y, w, file.body, t.secondary, 12) + 10;
        for i in file.checklist.len {
            scene.shell_control(targets, p, kgpui::Rect { x, y, w, 30 }, inbox_check + i, file.checklist[i], t, if b.checks[file.offset + i] { 1 } else { 0 });
            y += 34;
        }
    }
    y + 10
}

fn paint_inbox_tabs(b: AgentInbox&, items: const InboxItem[:], scene: kgpui::Scene&, targets: ShellTarget[>..<]&, p: kgpui::Rect, x: f32, y: f32, w: f32, t: Theme) {
    let capacity = max(1, ((w - 32) / 96) as! i64);
    let count = min(capacity, b.panes.len);
    let start = clamp(b.active_pane - count / 2, 0, b.panes.len - count);
    let end = start + count;
    var left = x;
    var right = x + w - 32;
    if start > 0 {
        scene.shell_control(targets, p, kgpui::Rect { left, y, 24, 30 }, inbox_tabs + 2 * (start - 1), "<", t);
        left += 24;
    }
    if end < b.panes.len {
        right -= 24;
        scene.shell_control(targets, p, kgpui::Rect { right, y, 24, 30 }, inbox_tabs + 2 * end, ">", t);
    }
    let width = (right - left) / count;
    for i in start..end {
        let key = b.panes[i];
        let label = if key == inbox_task_tab { items[b.selected].task } else if key == inbox_blank_tab { "New tab" } else { let entry = b.catalog[key]; items[entry.item].info.files[entry.file].name };
        let id = inbox_tabs + 2 * i;
        let active = i == b.active_pane;
        if active { scene.draw(p, kgpui::Rect { left, y, width, 30 }, t.border, kgpui::Paint.Fill { 8 }); }
        let tab = kgpui::Rect { left, y, width - 22, 30 };
        scene.shell_button(targets, id, kgpui::intersection(p, tab), str("Tab ", label), if active { 1 } else { 0 });
        scene.shell_label(tab, kgpui::Rect { left + 5, y, width - 28, 30 }, t.foreground, label, 12, true);
        let close = kgpui::Rect { left + width - 22, y, 22, 30 };
        scene.shell_button(targets, id + 1, kgpui::intersection(p, close), str("Close ", label), 0);
        scene.shell_label(p, kgpui::Rect { close.x + 5, y, 16, 30 }, t.secondary, "×", 14);
        left += width;
    }
    let add = kgpui::Rect { x + w - 30, y, 30, 30 };
    scene.shell_button(targets, inbox_add_tab, kgpui::intersection(p, add), "New tab", 0);
    scene.shell_label(p, kgpui::Rect { add.x + 8, y, 20, 30 }, t.foreground, "+", 16);
}

fn inbox_preview(scene: kgpui::Scene&, p: kgpui::Rect, t: Theme, x: f32, y: f32, w: f32, preset: InboxWireframe) {
    let clip = kgpui::intersection(p, kgpui::Rect { x, y, w, 80 });
    scene.draw(clip, kgpui::Rect { x, y, w, 80 }, t.muted, kgpui::Paint.Fill { 6 });
    let mid = x + w / 2;
    if preset == InboxWireframe.StarterCards {
        scene.draw(clip, kgpui::Rect { x + 8, y + 10, 52, 5 }, t.secondary, kgpui::Paint.Fill { 2 });
        scene.draw(clip, kgpui::Rect { x + 8, y + 19, min(78.0, w - 16), 4 }, t.border, kgpui::Paint.Fill { 2 });
        let card = (w - 26) / 3;
        for i in 3 {
            let left = x + 8 + i * (card + 5);
            scene.draw(clip, kgpui::Rect { left, y + 36, card, 34 }, t.border, kgpui::Paint.Fill { 4 });
            scene.draw(clip, kgpui::Rect { left + 4, y + 41, 8, 8 }, t.secondary, kgpui::Paint.Fill { 2 });
            scene.draw(clip, kgpui::Rect { left + 4, y + 57, card - 8, 3 }, t.secondary, kgpui::Paint.Fill { 1 });
        }
    } else if preset == InboxWireframe.SampleChart {
        scene.draw(clip, kgpui::Rect { x + 8, y + 10, 40, 5 }, t.secondary, kgpui::Paint.Fill { 2 });
        scene.draw(clip, kgpui::Rect { x + w - 32, y + 9, 24, 9 }, t.border, kgpui::Paint.Fill { 3 });
        let bars = [14, 22, 18, 30, 25, 36, 28];
        let bar = (w - 40) / 7;
        for i in bars.len { scene.draw(clip, kgpui::Rect { x + 8 + i * (bar + 4), y + 70 - bars[i], bar, bars[i] }, if bars[i] > 28 { t.secondary } else { t.border }, kgpui::Paint.Fill { 2 }); }
    } else if preset == InboxWireframe.MinimalNote {
        scene.draw(clip, kgpui::Rect { mid - 7, y + 15, 14, 14 }, t.border, kgpui::Paint.Fill { 4 });
        scene.draw(clip, kgpui::Rect { mid - 32, y + 34, 64, 5 }, t.secondary, kgpui::Paint.Fill { 2 });
        scene.draw(clip, kgpui::Rect { mid - 40, y + 44, 80, 4 }, t.border, kgpui::Paint.Fill { 2 });
        scene.draw(clip, kgpui::Rect { mid - 19, y + 55, 38, 10 }, t.secondary, kgpui::Paint.Fill { 3 });
    }
}

fn sheet_ref(cell: i64, cols: i64) -> u8[>..] {
    let col = min(25, cell % cols);
    return str("ABCDEFGHIJKLMNOPQRSTUVWXYZ"[col..col + 1], cell / cols + 1);
}
