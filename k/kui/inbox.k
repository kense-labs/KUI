namespace kui;
import std;
import string_store;

enum InboxTab { Open, Done }
enum InboxItemKind { Decision, Pick, Approval, Question }
enum InboxWireframe { None, StarterCards, SampleChart, MinimalNote }
struct InboxOption {
    id:        const u8[:], title: const u8[:], summary: const u8[:], recommended: bool,
    wireframe: InboxWireframe = InboxWireframe.None,
    pros:      const u8[:], cons: const u8[:],
}
struct InboxFact { label: const u8[:], value: const u8[:] }
enum InboxStepState { Done, WaitingOnYou, RunningNow, Later }
struct InboxTaskStep { label: const u8[:], state: InboxStepState }
enum InboxArtifactKind { Document, Sheet, Code, Folder }
struct InboxArtifact {
    name:  const u8[:], updated: const u8[:], kind: InboxArtifactKind, title: const u8[:], body: const u8[:],
    cells: const (const u8[:])[:], columns: i64, checklist: const (const u8[:])[:], initial: const bool[:], offset: i64,
}
struct InboxTaskInfo {
    project: const u8[:], status: const u8[:], started: const u8[:], goal: const u8[:],
    steps:   const InboxTaskStep[:], files: const InboxArtifact[:],
}
struct InboxItem {
    id:         const u8[:], kind: InboxItemKind, question: const u8[:], task: const u8[:],
    context:    const u8[:], at_short: const u8[:], at_long: const u8[:], app: const u8[:], unread: bool,
    options:    const InboxOption[:], facts: const InboxFact[:], suggestions: const (const u8[:])[:],
    done_label: const u8[:], info: InboxTaskInfo,
}
enum InboxAnswer { Choice, Approve, Decline }
struct InboxResponse { kind: InboxAnswer = InboxAnswer.Choice, option: i64 = -1, start: i64, end: i64 }
struct InboxState { done: bool, unread: bool, chosen: i64 = -1, answer: InboxResponse, label: TaskString }
enum AgentInboxEvent {
    OpenArtifact { item: i64, file: i64 }, ArtifactChanged { item: i64, file: i64, step: i64, done: bool },
    Select { index: i64 }, Decide { index: i64, answer: InboxResponse }, Later { index: i64 }, Reopen { index: i64 },
}
// A catalog index is stable across questions and deduplicated by filename.
struct InboxFileRef { item: i64, file: i64 }
let inbox_task_tab = -1;
let inbox_blank_tab = -2;
root struct AgentInbox {
    catalog:      InboxFileRef[>..<], panes: i64[>..<], active_pane: i64,
    sheet_cell:   i64, ascending: bool = true, quick_row: i64 = -1, quick_file: i64 = -1,
    folder_query: u8[>..<],
    announcement: u8[>..<],
    task_pane:    bool, checks: bool[>..<],
    scroll:       f32, detail_scroll: f32, inspector_scroll: f32, reveal: bool,
    clear_reply:  bool, suggestion: i64 = -1,
    tab:          InboxTab              = InboxTab.Open, selected: i64 = -1, last_sent: i64 = -1, mobile: bool, empty: bool, loading: bool,
    order:        i64[>..<], visible: i64[>..<], states: InboxState[>..<], data: u8[>..<], events: AgentInboxEvent[>..<],
}
fn open_count(b: AgentInbox&) -> i64 {
    var n = 0;
    for item in b.states { if !item.done { n++; } }
    n
}
// Reclaim completed answers after the host has consumed all pending events.
fn compact_inbox(b: AgentInbox&) {
    if b.events.len > 0 { return; }
    var kept: u8[>..<] = [];
    for i in b.states.len {
        var state = b.states[i];
        if !state.done { continue; }
        let key = state.label;
        let offset = kept.len - key.start;
        kept.append(b.inbox_text(key));
        state.label = TaskString { key.start + offset, key.end + offset };
        if state.answer.end > state.answer.start {
            state.answer.start += offset;
            state.answer.end += offset;
        }
        b.states[i] = state;
    }
    b.data.clear(); b.data.append(kept);
}
fn inbox_text(b: AgentInbox&, key: TaskString) -> const u8[:] { b.data[key.start..key.end] }
fn inbox_label(b: AgentInbox&, value: const u8[:]) -> TaskString {
    let start = b.data.len;
    b.data.append(value);
    TaskString { start, b.data.len }
}
fn refresh_inbox(b: AgentInbox&) {
    b.visible.clear();
    if b.empty { return; }
    for index in b.order { if b.states[index].done == (b.tab == InboxTab.Done) { b.visible.push(index); } }
}
fn default_option(item: InboxItem) -> i64 {
    for i in item.options.len { if item.options[i].recommended { return i; } }
    if item.options.len > 0 { 0 } else { -1 }
}
fn init_inbox(b: AgentInbox&, items: const InboxItem[:]) {
    b.announcement.clear();
    b.order.clear(); b.states.clear(); b.data.clear(); b.events.clear();
    b.last_sent = -1; b.mobile = false; b.task_pane = false; b.checks.clear();
    b.sheet_cell = 0; b.ascending = true; b.quick_row = -1; b.quick_file = -1;
    b.folder_query.clear();
    b.catalog.clear(); b.panes.clear(); b.panes.push(inbox_task_tab); b.active_pane = 0;
    b.scroll = 0; b.detail_scroll = 0; b.inspector_scroll = 0; b.clear_reply = false; b.suggestion = -1;
    for i in items.len {
        let item = items[i];
        for n in item.info.files.len {
            let file = item.info.files[n];
            if b.catalog_index(items, file.name) < 0 { b.catalog.push(InboxFileRef { i, n }); }
            if file.initial.len == 0 { continue; }
            assert(file.offset >= 0 && file.initial.len == file.checklist.len);
            b.checks.resize(max(b.checks.len, file.offset + file.initial.len), false);
            for n in file.initial.len { b.checks[file.offset + n] = file.initial[n]; }
        }
        let label = b.inbox_label(item.done_label);
        b.order.push(i);
        b.states.push(InboxState { done: item.done_label.len > 0, unread: item.unread, chosen: item.default_option(), label: label, .. });
    }
    b.refresh_inbox();
    b.selected = if b.visible.len > 0 { b.visible[0] } else { -1 };
}
fn select_inbox(b: AgentInbox&, index: i64, mobile: bool) -> bool {
    if index < -1 || index >= b.states.len { return false; }
    if index >= 0 {
        if b.states[index].done != (b.tab == InboxTab.Done) { return false; }
        b.states[index].unread = false;
    }
    b.reveal = true; b.detail_scroll = 0;
    if b.panes[b.active_pane] == inbox_task_tab { b.inspector_scroll = 0; }
    b.task_pane = false;
    if index >= 0 { b.ensure_task_tab(); }
    b.clear_reply = true;
    b.selected = index;
    b.mobile = mobile && index >= 0;
    b.events.push(AgentInboxEvent.Select { index });
    true
}
fn inbox_tab(b: AgentInbox&, tab: InboxTab) {
    b.tab = tab;
    b.refresh_inbox();
    let ok = b.select_inbox(if b.visible.len > 0 { b.visible[0] } else { -1 }, false);
}
fn inbox_position(b: AgentInbox&) -> i64 {
    for i in b.visible.len { if b.visible[i] == b.selected { return i; } }
    -1
}
fn step_inbox(b: AgentInbox&, forward: bool) -> bool {
    if b.visible.len == 0 { return false; }
    let pos = max(0, b.inbox_position());
    let next = if forward { min(pos + 1, b.visible.len - 1) } else { max(0, pos - 1) };
    b.select_inbox(b.visible[next], b.mobile)
}
fn inbox_ready(b: AgentInbox&) -> bool {
    b.tab == InboxTab.Open && !b.loading && !b.empty && b.selected >= 0 && b.selected < b.states.len && !b.states[b.selected].done
}
fn inbox_next(pos: i64, count: i64) -> i64 {
    if count == 0 { return -1; }
    if pos < count { pos } else { count - 1 }
}
fn submit_inbox(b: AgentInbox&, items: const InboxItem[:], text: const u8[:], kind: InboxAnswer = InboxAnswer.Choice) -> bool {
    if !b.inbox_ready() || b.selected >= items.len { return false; }
    let index = b.selected;
    let item = items[index];
    let value = task_trim(text);
    let pos = b.inbox_position();
    if pos < 0 || (item.kind == InboxItemKind.Question && value.len == 0) { return false; }
    var answer = InboxResponse { .. };
    if item.kind == InboxItemKind.Approval {
        answer.kind = if kind == InboxAnswer.Choice && value.len == 0 { InboxAnswer.Approve } else { kind };
    } else if item.kind != InboxItemKind.Question { answer.option = b.states[index].chosen; }
    if answer.option >= item.options.len { return false; }
    var label: TaskString = TaskString { .. };
    if answer.kind == InboxAnswer.Approve { label = b.inbox_label("Approved"); }
    else if answer.kind == InboxAnswer.Decline { label = b.inbox_label("Declined"); }
    else {
        let start = b.data.len;
        if answer.option >= 0 {
            b.data.append(item.options[answer.option].title);
            if value.len > 0 { b.data.append(" — "); }
        }
        answer.start = b.data.len;
        b.data.append(value);
        answer.end = b.data.len;
        if start == b.data.len { b.data.append("Answered"); }
        label = TaskString { start, b.data.len };
    }
    b.states[index].done = true;
    b.states[index].unread = false;
    b.states[index].answer = answer;
    b.states[index].label = label;
    b.announcement.clear();
    b.announcement.append(str("Sent. ", b.open_count(), " left."));
    b.last_sent = index;
    b.events.push(AgentInboxEvent.Decide { index, answer });
    b.refresh_inbox();
    let next = inbox_next(pos, b.visible.len);
    b.select_inbox(if next < 0 { -1 } else { b.visible[next] }, b.mobile)
}
fn defer_inbox(b: AgentInbox&) -> bool {
    if !b.inbox_ready() { return false; }
    let index = b.selected;
    var moving = false;
    for j in b.order.len {
        if b.order[j] == index { moving = true; }
        if moving && j + 1 < b.order.len { b.order[j] = b.order[j + 1]; }
    }
    b.order[b.order.len - 1] = index;
    b.states[index].unread = false;
    b.events.push(AgentInboxEvent.Later { index });
    b.refresh_inbox();
    b.select_inbox(b.visible[0], b.mobile)
}
fn reopen_inbox(b: AgentInbox&, index: i64) -> bool {
    if index < 0 || index >= b.states.len || !b.states[index].done { return false; }
    for i in b.order.len {
        if b.order[i] == index {
            for j in i { b.order[i - j] = b.order[i - j - 1]; }
            break;
        }
    }
    b.order[0] = index;
    b.states[index].done = false;
    b.states[index].label = TaskString { .. };
    b.states[index].answer = InboxResponse { .. };
    b.last_sent = -1;
    b.tab = InboxTab.Open;
    b.announcement.clear();
    b.announcement.append(str("Reopened. ", b.open_count(), " open."));
    b.events.push(AgentInboxEvent.Reopen { index });
    b.refresh_inbox();
    b.select_inbox(index, b.mobile)
}

fn catalog_index(b: AgentInbox&, items: const InboxItem[:], name: const u8[:]) -> i64 {
    for i in b.catalog.len {
        let ref = b.catalog[i];
        if items[ref.item].info.files[ref.file].name == name { return i; }
    }
    -1
}
fn pane_position(b: AgentInbox&, key: i64) -> i64 {
    for i in b.panes.len { if b.panes[i] == key { return i; } }
    -1
}
fn ensure_task_tab(b: AgentInbox&) {
    if b.pane_position(inbox_task_tab) >= 0 { return; }
    let count = b.panes.len;
    b.panes.push(inbox_task_tab);
    for j in count { b.panes[count - j] = b.panes[count - j - 1]; }
    b.panes[0] = inbox_task_tab;
    b.active_pane = 0; b.inspector_scroll = 0;
}
fn select_pane(b: AgentInbox&, pos: i64) -> bool {
    if pos < 0 || pos >= b.panes.len { return false; }
    b.active_pane = pos;
    b.inspector_scroll = 0;
    b.task_pane = true;
    true
}
fn add_inbox_tab(b: AgentInbox&) -> bool {
    b.panes.push(inbox_blank_tab);
    b.select_pane(b.panes.len - 1)
}
fn open_inbox_file(b: AgentInbox&, key: i64) -> bool {
    if key < 0 || key >= b.catalog.len { return false; }
    let ref = b.catalog[key];
    var pos = b.pane_position(key);
    if pos < 0 {
        if b.panes[b.active_pane] == inbox_blank_tab {
            pos = b.active_pane;
            b.panes[pos] = key;
        } else {
            pos = b.panes.len;
            b.panes.push(key);
        }
    }
    b.events.push(AgentInboxEvent.OpenArtifact { ref.item, ref.file });
    b.select_pane(pos)
}
fn inbox_after_close(active: i64, remaining: i64) -> i64 {
    if remaining == 0 { return 0; }
    if active >= remaining { return remaining - 1; }
    active
}
fn close_inbox_tab(b: AgentInbox&, pos: i64) -> bool {
    if pos < 0 || pos >= b.panes.len { return false; }
    for j in pos + 1..b.panes.len { b.panes[j - 1] = b.panes[j]; }
    let dropped = b.panes.pop();
    b.active_pane = inbox_after_close(b.active_pane, b.panes.len);
    b.inspector_scroll = 0;
    if b.panes.len == 0 {
        b.panes.push(inbox_task_tab);
        b.task_pane = false;
        b.mobile = false;
    }
    true
}

fn folder_order(file: InboxArtifact, ascending: bool, order: i64[>..<]&) {
    order.clear();
    if file.columns <= 0 || file.cells.len < file.columns { return; }
    for row in 1..file.cells.len / file.columns {
        let name = file.cells[row * file.columns];
        var pos = order.len;
        order.push(row);
        while pos > 0 {
            let prev = order[pos - 1];
            let other = file.cells[prev * file.columns];
            var cmp = name.len - other.len;
            for i in min(name.len, other.len) { if name[i] != other[i] { cmp = (name[i] as i64) - other[i]; break; } }
            if (ascending && cmp >= 0) || (!ascending && cmp <= 0) { break; }
            order[pos] = prev; pos--;
        }
        order[pos] = row;
    }
}
fn sheet_totals(file: InboxArtifact) -> i64, f64 {
    var count = 0;
    var sum:     f64      = 0;
    var cleaned: u8[>..<] = [];
    for i in file.columns..file.cells.len {
        let text = file.cells[i];
        var end = text.len;
        while end > 0 && text[end - 1] == '%' { end--; }
        while end >= 2 && text[end - 2..end] == "ms" { end -= 2; }
        cleaned.clear();
        for ch in text[..end] { if ch != ',' { cleaned.push(ch); } }
        let value, ok = parse_flt(trim(cleaned));
        if ok { count++; sum += value; }
    }
    return count, sum;
}
