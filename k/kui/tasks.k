namespace kui;
import std;
import kgpui;
import string_store;

enum TaskStatus { Planning, Running, Paused, Done, Cancelled }
enum TaskTab { Active, Done }
enum TaskGroupBy { Project, Status }
enum TaskAskKind { Decision, Pick, Approval, Question }
enum TaskRingTone { Amber, Teal, Orange, Green, Blue, Muted }

struct TaskStep { label: TaskString, done: bool }
struct TaskAsk { id: TaskString, question: TaskString, kind: TaskAskKind }
struct TaskDecision { task: i64, ask: TaskAsk, answer: TaskString, when: TaskString }
struct TaskHistory { task: i64, text: TaskString }
enum TaskArtifactKind { Doc, Sheet, Code, Folder, Image }
struct TaskArtifact { first_cell: i64, rows: i64, cols: i64, task: i64, name: TaskString, kind: TaskArtifactKind, meta: TaskString, title: TaskString, body: TaskString }
struct AgentTask {
    first_file: i64, files: i64,
    id:         TaskString, title: TaskString, project: i64, goal: TaskString,
    status:     TaskStatus   = TaskStatus.Running, status_text: TaskString, done_label: TaskString, has_done_label: bool,
    tone:       TaskRingTone = TaskRingTone.Teal, agent: TaskString, started: TaskString, updated: TaskString,
    steps:      i64, total: i64, completed: i64, asks: i64, pending: i64,
}
enum AgentTasksEvent {
    OpenArtifact { task: i64, artifact: i64 },
    SelectTask { task: i64 }, CreateTask { task: i64 },
    StepToggled { task: i64, step: i64, done: bool },
    StatusChanged { task: i64, status: TaskStatus },
    OpenInbox { task: i64, ask: i64 }, Navigate { route: TaskString },
    Approved { task: i64, ask: i64 },
}
struct TaskGroup { key: i64, start: i64, count: i64 }
// Append-only task indices keep callbacks and event payloads stable when
// a newly created task is inserted at the head of the display order.
root struct AgentTasks {
    agents_open:    bool, agents_motion: kgpui::AnimatedValue, agents_height: f32,
    cells:          TaskString[>..<], preview_edges: f32[>..<], measured_file: i64 = -1,
    composing_task: bool, choosing_project: bool, new_project: i64,
    pane:           i64, panes: i64[>..<], artifacts: TaskArtifact[>..<],
    tab:            TaskTab = TaskTab.Active, group_by: TaskGroupBy = TaskGroupBy.Project,
    cursor:         i64     = -1, keyboard: bool, reveal_cursor: bool,
    scroll:         f32, detail_scroll: f32,
    selected:       i64 = -1, loading: bool, empty: bool, inspector: bool, mobile_sheet: bool,
    data:           u8[>..<], projects: TaskString[>..<], tasks: AgentTask[>..<],
    steps:          TaskStep[>..<], asks: TaskAsk[>..<], history: TaskHistory[>..<],
    decisions:      TaskDecision[>..<], events: AgentTasksEvent[>..<],
    order:          i64[>..<], folded: i64[>..<], groups: TaskGroup[>..<], visible: i64[>..<],
}
fn save_task_text(board: AgentTasks&, value: const u8[:]) -> TaskString {
    let start = board.data.len;
    board.data.append(value);
    TaskString { start, board.data.len }
}
fn task_text(board: AgentTasks&, key: TaskString) -> const u8[:] { board.data[key.start..key.end] }
fn task_project(board: AgentTasks&, name: const u8[:]) -> i64 {
    for i in board.projects.len { if board.task_text(board.projects[i]) == name { return i; } }
    let label = board.save_task_text(name);
    board.projects.push(label);
    board.projects.len - 1
}
fn task_done(task: AgentTask) -> bool {
    task.status == TaskStatus.Done || task.status == TaskStatus.Cancelled || task.has_done_label
}
fn task_needs(task: AgentTask) -> i64 { if task.task_done() { 0 } else { task.pending } }
fn task_progress(task: AgentTask) -> f32 {
    if task.task_done() { return 1; }
    if task.total == 0 { return 0; }
    clamp((task.completed as f32) / task.total, 0.0, 1.0)
}
fn status_group(task: AgentTask) -> i64 {
    if task.task_done() { return 3; }
    if task.pending > 0 { return 1; }
    if task.status == TaskStatus.Planning || task.status == TaskStatus.Paused { return 2; }
    0
}
fn task_bucket(task: AgentTask, group_by: TaskGroupBy) -> i64 {
    if group_by == TaskGroupBy.Status { return task.status_group(); }
    task.project
}
// Counting sort preserves task order inside each project or status bucket.
fn visible_groups(board: AgentTasks&) {
    board.groups.clear(); board.visible.clear();
    if board.empty { return; }
    let count = if board.group_by == TaskGroupBy.Status { 4 } else { board.projects.len };
    var offsets: i64[>..<] = [];
    offsets.resize(count, 0);
    let done = board.tab == TaskTab.Done;
    for index in board.order {
        let task = board.tasks[index];
        if task.task_done() == done { offsets[task.task_bucket(board.group_by)]++; }
    }
    var sum = 0;
    for key in offsets.len {
        let n = offsets[key];
        if n > 0 { board.groups.push(TaskGroup { key, sum, n }); }
        offsets[key] = sum;
        sum += n;
    }
    board.visible.resize(sum, 0);
    for index in board.order {
        let task = board.tasks[index];
        if task.task_done() != done { continue; }
        let key = task.task_bucket(board.group_by);
        board.visible[offsets[key]] = index;
        offsets[key]++;
    }
}
fn active_task_count(board: AgentTasks&) -> i64 {
    if board.empty { return 0; }
    var n = 0;
    for t in board.tasks { if !t.task_done() { n++; } }
    n
}
fn total_needs_count(board: AgentTasks&) -> i64 {
    if board.empty { return 0; }
    var n = 0;
    for t in board.tasks { n += t.task_needs(); }
    n
}
fn is_folded(board: AgentTasks&, key: i64) -> bool {
    for item in board.folded { if item == key { return true; } }
    false
}
fn toggle_group(board: AgentTasks&, key: i64) {
    for i in board.folded.len {
        if board.folded[i] == key {
            board.folded[i] = board.folded[board.folded.len - 1];
            let removed = board.folded.pop();
            return;
        }
    }
    board.folded.push(key);
}
fn set_task_tab(board: AgentTasks&, tab: TaskTab) {
    if tab == board.tab { return; }
    board.scroll = 0; board.detail_scroll = 0;
    board.tab = tab;
    board.visible_groups();
    if board.selected < 0 || board.tasks[board.selected].task_done() != (tab == TaskTab.Done) {
        board.selected = if board.visible.len > 0 { board.visible[0] } else { -1 };
        board.panes.clear(); board.pane = 0;
        board.cursor = board.selected;
    }
}
fn set_task_group(board: AgentTasks&, group: TaskGroupBy) {
    if group == board.group_by { return; }
    board.scroll = 0;
    board.group_by = group;
    board.folded.clear();
    board.visible_groups();
}
fn select_task(board: AgentTasks&, index: i64) -> bool {
    if index < 0 || index >= board.tasks.len { return false; }
    board.detail_scroll = 0;
    board.pane = 0;
    board.agents_open = false;
    board.cursor = index;
    board.selected = index;
    board.inspector = true;
    board.mobile_sheet = true;
    board.events.push(AgentTasksEvent.SelectTask { index });
    true
}
fn new_task(board: AgentTasks&, id: const u8[:], title: const u8[:], project: const u8[:], status: TaskStatus) -> i64 {
    if id.len == 0 { return -1; }
    for task in board.tasks { if board.task_text(task.id) == id { return -1; } }
    let group = board.task_project(project);
    board.append_task(id, title, group, status)
}
fn append_task(board: AgentTasks&, id: const u8[:], title: const u8[:], group: i64, status: TaskStatus) -> i64 {
    let key = board.save_task_text(id);
    let name = board.save_task_text(title);
    let index = board.tasks.len;
    board.tasks.push(AgentTask { id: key, title: name, project: group, goal: name, status: status, steps: board.steps.len, asks: board.asks.len, .. });
    board.order.push(index);
    index
}
// Append steps and questions during import, before beginning the next task.
fn add_step(board: AgentTasks&, label: const u8[:], done: bool = false) {
    if board.tasks.len == 0 { return; }
    let i = board.tasks.len - 1;
    let text = board.save_task_text(label);
    board.steps.push(TaskStep { text, done });
    board.tasks[i].total++;
    if done { board.tasks[i].completed++; }
}
fn add_ask(board: AgentTasks&, id: const u8[:], question: const u8[:], kind: TaskAskKind) {
    if board.tasks.len == 0 { return; }
    let i = board.tasks.len - 1;
    let key = board.save_task_text(id);
    let text = board.save_task_text(question);
    board.asks.push(TaskAsk { key, text, kind });
    board.tasks[i].pending++;
}
fn record_task(board: AgentTasks&, index: i64, text: const u8[:]) {
    let message = board.save_task_text(text);
    board.history.push(TaskHistory { index, message });
}
fn create_task(board: AgentTasks&, title: const u8[:], project: const u8[:]) -> i64 {
    let name = task_trim(title);
    if name.len == 0 { return -1; }
    let group = board.task_project(project);
    board.plan_task(name, group)
}
fn plan_task(board: AgentTasks&, title: const u8[:], group: i64) -> i64 {
    let name = task_trim(title);
    if name.len == 0 || group < 0 || group >= board.projects.len { return -1; }
    var serial = board.tasks.len + 1;
    while true {
        let id = str("task-", serial);
        var used = false;
        for row in board.tasks { if board.task_text(row.id) == id { used = true; break; } }
        if !used { break; }
        serial++;
    }
    let i = board.append_plan(str("task-", serial), name, group);
    let task = board.tasks[i];
    for j in i { board.order[i - j] = board.order[i - j - 1]; }
    board.order[0] = i;
    if board.group_by == TaskGroupBy.Project && board.is_folded(task.project) { board.toggle_group(task.project); }
    board.empty = false;
    board.tab = TaskTab.Active;
    board.pane = 0;
    board.cursor = i;
    board.selected = i;
    board.inspector = true;
    board.events.push(AgentTasksEvent.CreateTask { i });
    board.visible_groups();
    i
}
fn toggle_step(board: AgentTasks&, i: i64, index: i64) -> bool {
    if i < 0 || i >= board.tasks.len || index < 0 || index >= board.tasks[i].total { return false; }
    let step = board.tasks[i].steps + index;
    let done = !board.steps[step].done;
    board.steps[step].done = done;
    board.tasks[i].completed += if done { 1 } else { -1 };
    board.events.push(AgentTasksEvent.StepToggled { i, index, done });
    true
}
fn change_status(board: AgentTasks&, i: i64, cancel: bool, refresh: bool = true) -> bool {
    if i < 0 || i >= board.tasks.len || board.tasks[i].task_done() { return false; }
    var task = board.tasks[i];
    if cancel {
        task.status = TaskStatus.Cancelled;
        task.status_text = board.save_task_text("Cancelled");
        task.done_label = task.status_text;
        task.has_done_label = true;
        task.pending = 0;
        board.record_task(i, "Cancelled by you");
    } else if task.status == TaskStatus.Paused {
        task.status = TaskStatus.Running;
        board.record_task(i, "Resumed execution");
    } else {
        task.status = TaskStatus.Paused;
        board.record_task(i, "Paused by you");
    }
    board.tasks[i] = task;
    board.events.push(AgentTasksEvent.StatusChanged { i, task.status });
    if refresh { board.visible_groups(); }
    true
}
fn approve_task(board: AgentTasks&, i: i64, refresh: bool = true) -> bool {
    if i < 0 || i >= board.tasks.len || board.tasks[i].pending == 0 { return false; }
    var task = board.tasks[i];
    let ask = task.asks;
    task.asks++; task.pending--;
    let answer = board.save_task_text("Approved");
    let stamp = board.save_task_text("Just now");
    board.decisions.push(TaskDecision { i, board.asks[ask], answer, stamp });
    for j in task.total {
        let step = task.steps + j;
        if !board.steps[step].done { board.steps[step].done = true; task.completed++; break; }
    }
    if task.total != 0 && task.completed == task.total {
        task.status = TaskStatus.Done;
        task.done_label = board.save_task_text("Now");
        task.has_done_label = true;
        task.tone = TaskRingTone.Green;
    }
    board.record_task(i, "Approved by you");
    board.tasks[i] = task;
    board.events.push(AgentTasksEvent.Approved { i, ask });
    if refresh { board.visible_groups(); }
    true
}

// Batch restore already has stable ids and rebuilds the display order once.
fn append_plan(board: AgentTasks&, id: const u8[:], name: const u8[:], group: i64) -> i64 {
    let i = board.append_task(id, name, group, TaskStatus.Planning);
    var task = board.tasks[i];
    task.status_text = board.save_task_text("Planning the steps");
    task.tone = TaskRingTone.Muted;
    task.agent = board.save_task_text("Orchestrator");
    task.updated = board.save_task_text("now");
    task.started = board.save_task_text("Just now");
    board.tasks[i] = task;
    board.add_step("Scope project context and inputs");
    board.add_step("Draft execution plan");
    board.add_step("Deliver verified output");
    board.record_task(i, "Created task and queued orchestrator planning");
    i
}

fn add_decision(b: AgentTasks&, question: const u8[:], answer: const u8[:], stamp: const u8[:]) {
    if b.tasks.len == 0 { return; }
    let q = b.save_task_text(question);
    let a = b.save_task_text(answer);
    let when = b.save_task_text(stamp);
    b.decisions.push(TaskDecision { b.tasks.len - 1, TaskAsk { question: q, kind: TaskAskKind.Decision, .. }, a, when });
}
fn animate_agents(b: AgentTasks&, now: i64, reduced: bool) -> bool {
    let state = b.agents_motion.follow(if b.agents_open { 82 } else { 0 }, 0.24, now, reduced);
    b.agents_height = clamp(state.value, 0.0, 82.0);
    state.active
}
