namespace kui;
import tasks;
import std;

fn artifact_kind(name: const u8[:]) -> TaskArtifactKind {
    let value = task_trim(name);
    var dot = -1;
    for i in value.len { if value[i] == 46 { dot = i; } }
    if dot < 0 { return TaskArtifactKind.Folder; }
    var ext: u8[>..] = [];
    for c in value[dot + 1..] { ext.push(if c >= 65 && c <= 90 { c + 32 } else { c }); }
    if ext == "csv" || ext == "xlsx" || ext == "tsv" { return TaskArtifactKind.Sheet; }
    if ext == "json" || ext == "ts" || ext == "rs" || ext == "sql" || ext == "py" { return TaskArtifactKind.Code; }
    if ext == "png" || ext == "jpg" || ext == "svg" || ext == "webp" { return TaskArtifactKind.Image; }
    TaskArtifactKind.Doc
}
fn add_artifact(b: AgentTasks&, name: const u8[:], meta: const u8[:] = "", title: const u8[:] = "", body: const u8[:] = "") {
    if b.tasks.len == 0 || name.len == 0 { return; }
    let i = b.tasks.len - 1;
    let label = b.save_task_text(name);
    let info = b.save_task_text(meta);
    let heading = b.save_task_text(title);
    let content = b.save_task_text(body);
    if b.tasks[i].files == 0 { b.tasks[i].first_file = b.artifacts.len; }
    b.tasks[i].files++;
    b.artifacts.push(TaskArtifact { b.cells.len, 0, 0, i, label, artifact_kind(name), info, heading, content });
}
fn open_artifact(b: AgentTasks&, index: i64) -> bool {
    if index < 0 || index >= b.artifacts.len { return false; }
    let file = b.artifacts[index];
    b.pane = 0;
    for i in b.panes.len {
        if b.task_text(b.artifacts[b.panes[i]].name) == b.task_text(file.name) { b.pane = i + 1; break; }
    }
    if b.pane == 0 { b.panes.push(index); b.pane = b.panes.len; }
    b.detail_scroll = 0;
    b.inspector = true;
    b.mobile_sheet = true;
    b.events.push(AgentTasksEvent.OpenArtifact { file.task, index });
    true
}
fn close_artifact(b: AgentTasks&, pane: i64) -> bool {
    if pane < 1 || pane > b.panes.len { return false; }
    for i in pane..b.panes.len { b.panes[i - 1] = b.panes[i]; }
    let removed = b.panes.pop();
    b.pane = min(b.pane, b.panes.len);
    b.detail_scroll = 0;
    true
}

fn add_sheet_row(b: AgentTasks&, cells: const (const u8[:])[:]) -> bool {
    if b.artifacts.len == 0 || cells.len == 0 { return false; }
    let index = b.artifacts.len - 1;
    let file = b.artifacts[index];
    if file.kind != TaskArtifactKind.Sheet || (file.cols != 0 && file.cols != cells.len) { return false; }
    for cell in cells {
        let key = b.save_task_text(cell);
        b.cells.push(key);
    }
    b.artifacts[index].cols = cells.len;
    b.artifacts[index].rows++;
    true
}
fn preview_file(b: AgentTasks&) -> i64 {
    if b.pane <= 0 || b.pane > b.panes.len { return -1; }
    let index = b.panes[b.pane - 1];
    let file = b.artifacts[index];
    if file.rows != 0 || file.body.start == file.body.end { return -1; }
    index
}
