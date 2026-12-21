namespace kui;
import kgpui;
import shell;
import brand;
import tasks;
import task_keys;
import task_composer;
import std;

let task_controls = 300000;
let task_agents = 319999;
let task_row = 400000;
let step_row = 500000;
let artifact_row = 600000;

fn task_action(b: AgentTasks&, id: i64, draft: const u8[:] = "") -> bool {
    if id >= task_new && id < task_row { return b.composer_action(id, draft); }
    if id >= task_key && id < task_key + task_keys.len { return b.task_key_action(id - task_key); }
    if id == task_agents {
        b.agents_open = !b.agents_open;
        let dest = b.save_task_text("Agent Orchestration");
        b.events.push(AgentTasksEvent.Navigate { dest });
        return true;
    }
    b.keyboard = false;
    if id == task_controls { b.set_task_tab(TaskTab.Active); }
    else if id == task_controls + 1 { b.set_task_tab(TaskTab.Done); }
    else if id == task_controls + 2 { b.set_task_group(if b.group_by == TaskGroupBy.Project { TaskGroupBy.Status } else { TaskGroupBy.Project }); }
    else if id == task_controls + 3 { return b.change_status(b.selected, false); }
    else if id == task_controls + 4 { return b.change_status(b.selected, true); }
    else if id == task_controls + 5 {
        if b.selected < 0 { return false; }
        let task = b.tasks[b.selected];
        if task.task_needs() == 0 { return false; }
        if b.asks[task.asks].kind == TaskAskKind.Approval { return b.approve_task(b.selected); }
        b.events.push(AgentTasksEvent.OpenInbox { b.selected, task.asks });
        let inbox = b.save_task_text("Inbox");
        b.events.push(AgentTasksEvent.Navigate { inbox });
    }
    else if id == task_controls + 6 { b.mobile_sheet = false; }
    else if id == task_controls + 7 { b.pane = 0; b.detail_scroll = 0; }
    else if id == task_controls + 8 { if b.panes.len == 0 { return false; } b.pane = b.pane % b.panes.len + 1; b.detail_scroll = 0; }
    else if id == task_controls + 9 { return b.close_artifact(b.pane); }
    else if id >= artifact_row { return b.open_artifact(id - artifact_row); }
    else if id >= step_row { return b.toggle_step(b.selected, id - step_row); }
    else if id >= task_row { return b.select_task(id - task_row); }
    else if id >= task_controls + 10 { b.cursor = group_cursor(id - task_controls - 10); b.toggle_group(id - task_controls - 10); }
    else { return false; }
    true
}
fn scroll_tasks(b: AgentTasks&, f: ShellFrame, x: f32, dy: f32) {
    if (f.viewport.w < 860 && b.mobile_sheet) || (f.panel.w > 0 && x >= f.panel.x) { b.detail_scroll += dy; }
    else { b.scroll += dy; }
}
fn paint_tasks(b: AgentTasks&, f: ShellFrame, scene: kgpui::Scene&, targets: ShellTarget[>..<]&, t: Theme, draft: const u8[:] = "") {
    let page = f.page;
    let x = page.x + 16;
    let w = page.w - 32;
    let top = page.y + 52;
    let done = b.tab == TaskTab.Done;
    scene.shell_label(page, kgpui::Rect { x, top, w - 96, 30 }, t.foreground, str("Tasks   ", b.active_task_count(), " active    ", b.total_needs_count(), " waiting"), 17);
    scene.shell_control(targets, page, kgpui::Rect { x, top + 34, 72, 30 }, task_controls, "Active", t, if done { 0 } else { 1 });
    scene.shell_control(targets, page, kgpui::Rect { x + 76, top + 34, 62, 30 }, task_controls + 1, "Done", t, if done { 1 } else { 0 });
    scene.shell_control(targets, page, kgpui::Rect { x + w - 116, top + 34, 116, 30 }, task_controls + 2, if b.group_by == TaskGroupBy.Project { "By project" } else { "By status" }, t);
    if b.projects.len > 0 { scene.shell_control(targets, page, kgpui::Rect { x + w - 90, top, 90, 30 }, task_new, "New task", t, if b.composing_task { 1 } else { 0 }); }
    var y = top + 74;
    if b.composing_task && b.projects.len > 0 { y = b.paint_composer(scene, targets, page, y, t, draft); }
    if b.loading || b.visible.len == 0 {
        scene.shell_label(page, kgpui::Rect { x, y, w, 40 }, t.secondary, if b.loading { "Loading tasks..." } else { "No tasks" });
    }
    let list = kgpui::Rect { page.x, y, page.w, max(0.0, page.y + page.h - y - 6) };
    var height = 28 * b.groups.len;
    for g in b.groups { if !b.is_folded(g.key) { height += 36 * g.count; } }
    b.reveal_task_cursor(list.h);
    b.scroll = clamp(b.scroll, 0.0, max(0.0, height - list.h));
    y -= b.scroll;
    let names = ["Running", "Waiting on you", "Queued", "Done tasks"];
    for group in b.groups {
        if b.loading || y >= list.y + list.h { break; }
        let key = group.key;
        let folded = b.is_folded(key);
        let name = if b.group_by == TaskGroupBy.Project { b.task_text(b.projects[key]) } else { names[key] };
        scene.shell_control(targets, list, kgpui::Rect { x, y, w, 26 }, task_controls + 10 + key, name, t, if folded { 1 } else { 0 });
        if b.keyboard && b.cursor == group_cursor(key) { scene.draw(list, kgpui::Rect { x, y, w, 26 }, t.secondary, kgpui::Paint.Stroke { 7, 1 }); }
        y += 28;
        if folded { continue; }
        let skip = min(group.count, max(0, ((list.y - y) / 36) as! i64));
        y += 36 * skip;
        for j in skip..group.count {
            if y >= list.y + list.h { break; }
            let index = b.visible[group.start + j];
            let task = b.tasks[index];
            scene.shell_control(targets, list, kgpui::Rect { x, y, w - 90, 34 }, task_row + index, b.task_text(task.title), t, if index == b.selected { 1 } else { 0 });
            if b.keyboard && b.cursor == index { scene.draw(list, kgpui::Rect { x, y, w - 90, 34 }, t.secondary, kgpui::Paint.Stroke { 7, 1 }); }
            let status = if task.task_done() { b.task_text(task.done_label) } else if task.pending > 0 { "Waiting" } else if task.status == TaskStatus.Paused { "Paused" } else if task.status == TaskStatus.Planning { "Planning" } else { "Running" };
            scene.shell_label(list, kgpui::Rect { x + w - 80, y, 80, 30 }, t.secondary, status, 12);
            scene.draw(list, kgpui::Rect { x + w - 80, y + 28, 64, 2 }, t.border, kgpui::Paint.Fill { 1 });
            scene.draw(list, kgpui::Rect { x + w - 80, y + 28, 64 * task.task_progress(), 2 }, t.foreground, kgpui::Paint.Fill { 1 });
            y += 36;
        }
    }
    if b.selected < 0 || b.loading || b.empty { return; }
    let sheet = f.viewport.w < 860;
    if sheet && !b.mobile_sheet { return; }
    let p = if sheet { page } else { f.panel };
    if p.w < 100 { return; }
    if sheet { targets.clear(); }
    scene.draw(p, p, t.surface, kgpui::Paint.Fill { 12 });
    let task = b.tasks[b.selected];
    let left = p.x + 16;
    let width = p.w - 32;
    y = p.y + 56;
    if sheet { scene.shell_control(targets, p, kgpui::Rect { left, y, width, 30 }, task_controls + 6, "Back to tasks", t); y += 42; }
    if b.panes.len > 0 {
        scene.shell_control(targets, p, kgpui::Rect { left, y, 60, 32 }, task_controls + 7, "Task", t, if b.pane == 0 { 1 } else { 0 });
        let next = b.pane % b.panes.len;
        let label = b.task_text(b.artifacts[b.panes[next]].name);
        scene.shell_control(targets, p, kgpui::Rect { left + 64, y, width - 102, 32 }, task_controls + 8, str("Open ", label), t);
        if b.pane > 0 {
            let close = kgpui::Rect { left + width - 32, y, 32, 32 };
            scene.shell_button(targets, task_controls + 9, close, "Close artifact");
            scene.shell_label(p, close, t.foreground, "  x", 14);
        }
        y += 38;
    }
    let body = kgpui::Rect { p.x, y, p.w, max(0.0, p.y + p.h - y - 6) };
    if b.pane > 0 { b.paint_artifact(body, scene, t); return; }
    var records = 0;
    var answers = 0;
    for record in b.history { if record.task == b.selected { records++; } }
    for decision in b.decisions { if decision.task == b.selected { answers++; } }
    let content = 74 + 34 * task.files + 38 * task.total + (if task.task_needs() > 0 { 92 } else { 0 }) +
        42 + b.agents_height + 96 + (if records > 0 { 32 + 24 * records } else { 0 }) + (if answers > 0 { 32 + 48 * answers } else { 0 });
    b.detail_scroll = clamp(b.detail_scroll, 0.0, max(0.0, content - body.h));
    y -= b.detail_scroll;
    scene.shell_label(body, kgpui::Rect { left, y, width, 30 }, t.foreground, b.task_text(task.title), 19);
    scene.shell_label(body, kgpui::Rect { left, y + 32, width, 28 }, t.secondary, if task.has_done_label { b.task_text(task.done_label) } else { b.task_text(task.status_text) }, 13);
    y += 74;
    for j in task.total {
        let step = b.steps[task.steps + j];
        scene.shell_control(targets, body, kgpui::Rect { left, y, width, 34 }, step_row + j, b.task_text(step.label), t, if step.done { 1 } else { 0 });
        y += 38;
    }
    if task.task_needs() > 0 {
        scene.shell_label(body, kgpui::Rect { left, y, width, 34 }, t.secondary, b.task_text(b.asks[task.asks].question), 12);
        scene.shell_control(targets, body, kgpui::Rect { left, y + 36, width, 34 }, task_controls + 5, if b.asks[task.asks].kind == TaskAskKind.Approval { "Approve" } else { "Decide" }, t);
        y += 92;
    }
    scene.shell_control(targets, body, kgpui::Rect { left, y, width, 32 }, task_agents, "Show agents", t, if b.agents_open { 1 } else { 0 });
    y += 42;
    let card = kgpui::Rect { left, y, width, 76 };
    let drawer = kgpui::intersection(body, kgpui::Rect { left, y, width, b.agents_height });
    if drawer.h > 0 {
        scene.draw(drawer, card, t.border, kgpui::Paint.Stroke { 9, 1 });
        scene.shell_label(drawer, kgpui::Rect { left + 8, y + 4, width - 94, 28 }, t.foreground, "Orchestrator + 2 workers", 12);
        let apps = ["github", "linear", "slack"];
        var raster = BrandRaster { .. };
        for i in apps.len {
            let pos = kgpui::Rect { left + width - 80 + 24 * i, y + 8, 20, 20 };
            assert(raster.paint_brand(scene, apps[i], false, drawer, pos, 9000 + i));
        }
        if !task.task_done() && b.agents_open {
            scene.shell_control(targets, drawer, kgpui::Rect { left + 8, y + 36, 94, 32 }, task_controls + 3, if task.status == TaskStatus.Paused { "Resume" } else { "Pause" }, t);
            scene.shell_control(targets, drawer, kgpui::Rect { left + 106, y + 36, 112, 32 }, task_controls + 4, "Cancel task", t);
        }
    }
    y += b.agents_height;
    for j in task.files {
        let index = task.first_file + j;
        let file = b.artifacts[index];
        scene.shell_control(targets, body, kgpui::Rect { left, y, width, 30 }, artifact_row + index, b.task_text(file.name), t);
        y += 34;
    }
    scene.shell_label(body, kgpui::Rect { left, y, width, 28 }, t.secondary, str("Project    ", b.task_text(b.projects[task.project])), 13);
    scene.shell_label(body, kgpui::Rect { left, y + 28, width, 28 }, t.secondary, str("Started    ", b.task_text(task.started)), 13);
    if task.agent.start != task.agent.end {
        scene.shell_label(body, kgpui::Rect { left, y + 56, width, 28 }, t.secondary, str("Agent    ", b.task_text(task.agent)), 13);
    }
    y += if task.agent.start == task.agent.end { 60 } else { 88 };
    if records > 0 {
        scene.shell_label(body, kgpui::Rect { left, y, width, 32 }, t.foreground, "What happened so far", 14);
        y += 32;
        for i in b.history.len {
            let record = b.history[b.history.len - i - 1];
            if record.task != b.selected { continue; }
            if y > body.y + body.h { return; }
            scene.shell_label(body, kgpui::Rect { left, y, width, 24 }, t.secondary, b.task_text(record.text), 12);
            y += 24;
        }
    }
    if answers > 0 {
        scene.shell_label(body, kgpui::Rect { left, y, width, 32 }, t.foreground, "Decided", 14);
        y += 32;
        for i in b.decisions.len {
            let decision = b.decisions[b.decisions.len - i - 1];
            if decision.task != b.selected { continue; }
            if y > body.y + body.h { return; }
            scene.shell_label(body, kgpui::Rect { left, y, width, 24 }, t.foreground, b.task_text(decision.ask.question), 12);
            scene.shell_label(body, kgpui::Rect { left, y + 24, width, 24 }, t.secondary, str(b.task_text(decision.answer), "   ", b.task_text(decision.when)), 12);
            y += 48;
        }
    }
}

fn paint_artifact(b: AgentTasks&, body: kgpui::Rect, scene: kgpui::Scene&, t: Theme) {
    let index = b.panes[b.pane - 1];
    let file = b.artifacts[index];
    let x = body.x + 16;
    let w = body.w - 32;
    let code = file.kind == TaskArtifactKind.Code;
    let sheet = file.rows > 0;
    let inset: f32 = if code { 12 } else { 0 };
    let wrap = max(1.0, w - 2 * inset);
    let name = b.task_text(file.name);
    let text = b.task_text(file.body);
    var e = kgpui::Editor { .. };
    var lines: kgpui::TextLine[>..<] = [];
    if !sheet {
        if text.len == 0 { assert(e.load_text(str("Generated workspace artifact ", name, " ready for review."))); }
        else { assert(e.load_text(text)); }
        if b.measured_file != index || !e.plan_rows(b.preview_edges, wrap, lines) {
            var edges: f32[>..<] = [];
            for j in e.boundaries.len - 1 {
                edges.push(0);
                edges.push(if e.text[e.boundaries[j]] < 128 { 7 } else { 13 });
            }
            assert(e.plan_rows(edges, wrap, lines));
        }
    }
    let heading = !sheet && !code && file.title.end > file.title.start;
    let start: f32 = if heading { 106 } else { 68 };
    let height = start + (if sheet { 28 * file.rows } else { 20 * lines.len }) + 2 * inset + 12;
    b.detail_scroll = clamp(b.detail_scroll, 0.0, max(0.0, height - body.h));
    let y = body.y + 8 - b.detail_scroll;
    scene.shell_label(body, kgpui::Rect { x, y, w, 26 }, t.foreground, name, 14);
    scene.shell_label(body, kgpui::Rect { x, y + 26, w, 22 }, t.secondary, if file.meta.start == file.meta.end { "Updated 4m ago" } else { b.task_text(file.meta) }, 12);
    if sheet {
        let table = kgpui::Rect { x, y + start, w, file.rows * 28 };
        scene.draw(body, kgpui::Rect { x, table.y, w, 28 }, t.muted, kgpui::Paint.Fill { 6 });
        scene.draw(body, table, t.border, kgpui::Paint.Stroke { 8, 1 });
        let col = (w - 16) / file.cols;
        for row in file.rows {
            let top = table.y + 28 * row;
            if top > body.y + body.h { break; }
            if top + 28 < body.y { continue; }
            if row > 0 { scene.draw(body, kgpui::Rect { x, top, w, 1 }, t.border, kgpui::Paint.Fill { 0 }); }
            for c in file.cols {
                let cell = b.cells[file.first_cell + row * file.cols + c];
                scene.shell_label(body, kgpui::Rect { x + 8 + c * col, top, col, 28 }, if row == 0 || c != 0 { t.secondary } else { t.foreground }, b.task_text(cell), 12);
            }
        }
        return;
    }
    if heading { scene.shell_label(body, kgpui::Rect { x, y + 58, w, 34 }, t.foreground, b.task_text(file.title), 15); }
    if code { scene.draw(body, kgpui::Rect { x, y + start, w, 20 * lines.len + 2 * inset }, t.muted, kgpui::Paint.Fill { 10 }); }
    for i in lines.len {
        let line = lines[i];
        let top = y + start + inset + 20 * i;
        if top > body.y + body.h { break; }
        if line.start == line.end || top + 20 < body.y { continue; }
        scene.shell_label(body, kgpui::Rect { x + inset, top, wrap, 20 }, t.foreground, e.text[e.boundaries[line.start]..e.boundaries[line.end]], 13);
    }
}
