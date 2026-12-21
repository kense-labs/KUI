import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.browser;
import base64;
import binary;
import kui from "./kui";
import shell_demo;
import inbox_data;
import task_data;
import std;
import os;
fn num(v: u8[:]) -> i64 { let n, ok = parse_int(v); assert(ok); n }
fn unpack(a: const i64[:]) -> kgpui::AnimatedValue {
    kgpui::AnimatedValue { kgpui::Slide { a[0] / 1000.0, a[1] / 1000.0, a[2] }, a[3] / 1000.0, true }
}
fn pack(v: kgpui::AnimatedValue) -> u8[>..] {
    str((v.slide.from * 1000) as! i64, " ", (v.slide.velocity * 1000) as! i64, " ", v.slide.at, " ", (v.target * 1000) as! i64)
}
fn main() {
    let argv = args();
    var a = [0; 42];
    // User text travels as individual WASI arguments, outside numeric frame state.
    let draft = argv[argv.len - 3];
    let added = num(argv[argv.len - 4]);
    let state_end = argv.len - 9 - 2 * added;
    assert(state_end == 8 || state_end >= a.len + 3);
    let query = argv[argv.len - 1];
    for i in min(a.len, state_end - 1) { a[i] = num(argv[i + 1]); }
    var s = kui::AppShell { active: 2, .. };
    var host = shell_demo::Screen { .. };
    if argv[argv.len - 2] == "1" { s.layout = kui::AppShellLayout.Flat; }
    if argv[argv.len - 2] == "2" { s.chat = true; s.active = 0; host.page = 0; }
    var inbox = kui::AgentInbox { .. };
    shell_demo::init_inbox_sample(inbox);
    inbox.folder_query.append(argv[state_end + 4]);
    var board = kui::AgentTasks { .. };
    var work = kui::WorkArea { .. };
    var journal: i64[>..<] = [];
    let tasks = argv[argv.len - 2] == "3";
    if tasks { task_data::sample(board); }
    if state_end > 8 {
        work.active = num(argv[43]);
        var end = state_end;
        if tasks {
            let pane_count = num(argv[end - 1]);
            end -= pane_count + 1;
            inbox.panes.clear();
            for i in pane_count { inbox.panes.push(num(argv[end + i])); }
            end -= 5;
            inbox.inspector_scroll = num(argv[end + 4]);
            inbox.sheet_cell = num(argv[end]); inbox.ascending = num(argv[end + 1]) == 1;
            inbox.quick_row = num(argv[end + 2]); inbox.quick_file = num(argv[end + 3]);
            end -= 2 + inbox.checks.len;
            inbox.task_pane = num(argv[end]) == 1;
            inbox.active_pane = num(argv[end + 1]); assert(inbox.active_pane >= 0 && inbox.active_pane < pane_count);
            for i in inbox.checks.len { inbox.checks[i] = num(argv[end + 2 + i]) == 1; }
            end -= 2;
            inbox.scroll = num(argv[end]);
            inbox.detail_scroll = num(argv[end + 1]);
            end -= 4 + 10 * inbox.states.len;
            inbox.tab = if num(argv[end]) == 1 { kui::InboxTab.Done } else { kui::InboxTab.Open };
            inbox.selected = num(argv[end + 1]);
            inbox.mobile = num(argv[end + 2]) == 1;
            inbox.last_sent = num(argv[end + 3]);
            inbox.data.clear();
            var raw: u8[>..] = []; assert(base64::decode(raw, argv[state_end + 2])); inbox.data.append(raw);
            for i in inbox.states.len {
                let at = end + 4 + 10 * i;
                inbox.order[i] = num(argv[at]);
                let kind = num(argv[at + 6]);
                let answer = kui::InboxResponse { if kind == 1 { kui::InboxAnswer.Approve } else if kind == 2 { kui::InboxAnswer.Decline } else { kui::InboxAnswer.Choice }, num(argv[at + 7]), num(argv[at + 8]), num(argv[at + 9]) };
                inbox.states[i] = kui::InboxState { num(argv[at + 1]) == 1, num(argv[at + 2]) == 1, num(argv[at + 3]), answer, kui::TaskString { num(argv[at + 4]), num(argv[at + 5]) } };
            }
            inbox.refresh_inbox();
            let base = board.tasks.len;
            for i in added {
                let offset = state_end + 5 + 2 * i;
                let project = num(argv[offset]);
                assert(project >= 0 && project < board.projects.len);
                let index = board.append_plan(str("task-", base + i + 1), kui::task_trim(argv[offset + 1]), project);
            }
            for i in added { board.order[i] = board.tasks.len - i - 1; }
            for i in base { board.order[added + i] = i; }
            end -= 5;
            board.agents_open = num(argv[end]) == 1;
            var motion = [0; 4];
            for i in 4 { motion[i] = num(argv[end + i + 1]); }
            board.agents_motion = unpack(motion);
            end -= 3;
            board.composing_task = num(argv[end]) == 1;
            board.choosing_project = num(argv[end + 1]) == 1;
            board.new_project = num(argv[end + 2]);
            let count = num(argv[end - 1]);
            end -= count + 2;
            board.pane = num(argv[end]);
            for i in count { board.panes.push(num(argv[end + i + 1])); }
            // Reapply actions in order. Approving before a step toggle and
            // approving after one can give different completion states.
            let entries = num(argv[end - 1]);
            end -= 1 + 2 * entries;
            for i in entries {
                let index = num(argv[end + 2 * i]);
                let op = num(argv[end + 2 * i + 1]);
                if op == kui::task_controls + 5 { assert(board.approve_task(index, false)); }
                else if op >= kui::step_row { assert(board.toggle_step(index, op - kui::step_row)); }
                else { assert(board.change_status(index, op == kui::task_controls + 4, false)); }
                journal.push(index);
                journal.push(op);
            }
            end -= 9;
            board.cursor = num(argv[end]);
            board.keyboard = num(argv[end + 1]) == 1;
            end += 2;
            board.scroll = num(argv[end]);
            board.detail_scroll = num(argv[end + 1]);
            end += 2;
            board.selected = num(argv[end]);
            board.mobile_sheet = num(argv[end + 1]) == 1;
            if num(argv[end + 2]) == 1 { board.tab = kui::TaskTab.Done; }
            if num(argv[end + 3]) == 1 { board.group_by = kui::TaskGroupBy.Status; }
            let mask = num(argv[end + 4]);
            for j in 4 { if ((mask >> j) & 1) == 1 { board.toggle_group(j); } }
            board.events.clear();
            board.visible_groups();
        }
        for i in 44..end { work.tabs.push(num(argv[i])); }
        assert(work.active >= 0 && work.active < work.tabs.len);
        s.active = a[7]; s.collapsed = a[8] == 1; s.mobile = a[9] == 1; s.panel_open = a[10] == 1;
        s.side = a[11]; s.panel = a[12]; s.drag = a[13]; s.origin = a[14]; s.initial = a[15];
        host = shell_demo::Screen { a[16], s.panel_open, a[17] };
        s.sidebar = unpack(a[18..22]); s.inspector = unpack(a[22..26]); s.drawer = unpack(a[26..30]);
        s.guide = kui::Guide { a[33], a[34] != 0, a[35], a[36] };
        s.overlay_id = a[37]; s.overlay = unpack(a[38..42]);
        s.menu = kui::ShellMenu { a[30], a[31], a[32] };
    }
    work.ensure_tab();
    var hosts = kgpui::Store<shell_demo::Screen> { .. };
    var events = kgpui::Emitter<shell_demo::Screen, kui::AppShellEvent> { .. };
    var binding = kui::ShellBinding<shell_demo::Screen> { .. };
    let handle = hosts.create(host);
    assert(binding.bind_page(events, hosts, handle, 1));
    var panel = kui::PanelBinding<shell_demo::Screen> { .. };
    assert(panel.bind_panel(hosts, handle, 1));
    defer panel.unbind_panel(hosts);
    let v = kgpui::Rect { 0, 0, a[0], a[1] };
    let now = a[2];
    let reduced = a[3] == 1;
    let f = s.shell_frame(v, shell_demo::available(panel, hosts), now, reduced);
    let before = board.tasks.len;
    var id = a[4];
    let config = shell_demo::profile(s);
    let results = config.shell_results(query);
    if id == 100031 || id == 100032 { s.menu.menu_move(results, id == 100031); id = 0; }
    if id == 100033 { id = s.menu.menu_option(results); }
    if id == 100034 { s.menu.selected = 0; id = 0; }
    if id == 100037 { inbox.scroll_inbox(f, a[6], a[5]); id = 0; }
    if id == 100036 { board.scroll_tasks(f, a[6], a[5]); id = 0; }
    if id == 100035 { s.scroll_nav(f, config, a[5]); id = 0; }
    let history = board.history.len;
    let selected = board.selected;
    if id == 5 || id == 6 { let ok = s.start_resize(f, id - 4, a[5], a[6] >= 2); }
    else if id == 7 { s.drag_shell(a[5]); }
    else if id == 8 { s.drag = 0; }
    else if id > 0 { shell_demo::action(board, inbox, work, s, f, events, hosts, id, if s.active == 1 { argv[state_end + 3] } else { draft }); }
    if board.tasks.len == before && (board.history.len > history || (id >= kui::step_row && id < kui::artifact_row && selected >= 0 && id - kui::step_row < board.tasks[selected].total)) {
        journal.push(selected);
        journal.push(id);
    }
    let animating_agents = board.animate_agents(now, reduced);
    let index = board.preview_file();
    if index >= 0 && s.active == 2 {
        if num(argv[state_end]) != index {
            var editor = kgpui::Editor { .. };
            assert(editor.load_text(board.task_text(board.artifacts[index].body)));
            var units: u8[>..] = [];
            for n in editor.units { units.append(str(" ", n)); }
            print("measure ", index, " ", browser::encode(editor.text), units);
            return;
        }
        var bytes: u8[>..] = [];
        assert(base64::decode(bytes, argv[state_end + 1]) && bytes.len % 8 == 0);
        for n in bytes.len / 4 { board.preview_edges.push(binary::u32le(bytes, n * 4) / 1000.0); }
        board.measured_file = index;
    }
    let frame = s.shell_frame(v, shell_demo::available(panel, hosts), now, reduced);
    host = shell_demo::resolve(binding, hosts);
    var scene = kgpui::Scene { .. };
    var targets: kui::ShellTarget[>..<] = [];
    shell_demo::draw(board, inbox, work, s, frame, host, scene, targets, query, if board.tasks.len > before { "" } else { draft });
    var tabs: u8[>..] = [];
    for tool in work.tabs { tabs.append(str(" ", tool)); }
    if tasks {
        var mask = 0;
        for key in board.folded { mask = mask | (1 << key); }
        tabs.append(str(" ", board.cursor, " ", if board.keyboard { 1 } else { 0 }, " ", board.scroll as! i64, " ", board.detail_scroll as! i64, " ", board.selected, " ", if board.mobile_sheet { 1 } else { 0 }, " ", if board.tab == kui::TaskTab.Done { 1 } else { 0 }, " ", if board.group_by == kui::TaskGroupBy.Status { 1 } else { 0 }, " ", mask));
        for entry in journal { tabs.append(str(" ", entry)); }
        tabs.append(str(" ", journal.len / 2));
        tabs.append(str(" ", board.pane));
        for index in board.panes { tabs.append(str(" ", index)); }
        tabs.append(str(" ", board.panes.len, " ", if board.composing_task { 1 } else { 0 }, " ", if board.choosing_project { 1 } else { 0 }, " ", board.new_project, " ", if board.agents_open { 1 } else { 0 }, " ", pack(board.agents_motion)));
        tabs.append(str(" ", if inbox.tab == kui::InboxTab.Done { 1 } else { 0 }, " ", inbox.selected, " ", if inbox.mobile { 1 } else { 0 }, " ", inbox.last_sent));
        for i in inbox.states.len {
            let v = inbox.states[i];
            let kind = match v.answer.kind { Approve => 1, Decline => 2, Choice => 0 };
            tabs.append(str(" ", inbox.order[i], " ", if v.done { 1 } else { 0 }, " ", if v.unread { 1 } else { 0 }, " ", v.chosen, " ", v.label.start, " ", v.label.end, " ", kind, " ", v.answer.option, " ", v.answer.start, " ", v.answer.end));
        }
        tabs.append(str(" ", inbox.scroll as! i64, " ", inbox.detail_scroll as! i64, " ", if inbox.task_pane { 1 } else { 0 }, " ", inbox.active_pane));
        for value in inbox.checks { tabs.append(str(" ", if value { 1 } else { 0 })); }
        tabs.append(str(" ", inbox.sheet_cell, " ", if inbox.ascending { 1 } else { 0 }, " ", inbox.quick_row, " ", inbox.quick_file, " ", inbox.inspector_scroll as! i64));
        for pane in inbox.panes { tabs.append(str(" ", pane)); }
        tabs.append(str(" ", inbox.panes.len));
    }
    print(s.active, " ", if s.collapsed { 1 } else { 0 }, " ", if s.mobile { 1 } else { 0 }, " ", if s.panel_open { 1 } else { 0 }, " ", s.side, " ", s.panel, " ", s.drag, " ", s.origin, " ", s.initial, " ", host.page, " ", host.changes, " ", pack(s.sidebar), " ", pack(s.inspector), " ", pack(s.drawer), " ", s.menu.open, " ", s.menu.workspace, " ", s.menu.selected, " ", s.guide.news, " ", if s.guide.expanded { 1 } else { 0 }, " ", s.guide.checks, " ", s.guide.scroll, " ", s.overlay_id, " ", pack(s.overlay), " ", work.active, tabs);
    print(if frame.animating || animating_agents { 1 } else { 0 }, " ", frame.side.w, " ", frame.panel.w, " ", config.shell_route(host.page));
    if tasks {
        print("inbox ", browser::encode(inbox.data), " ", if inbox.clear_reply { 1 } else { 0 }, " ", inbox.open_count(), " ", browser::encode(inbox.announcement));
        if inbox.suggestion >= 0 { print("suggest ", browser::encode(inbox_data::items[inbox.selected].suggestions[inbox.suggestion])); }
    }
    if board.tasks.len > before { print("created ", board.new_project); }
    for target in targets {
        let r = target.rect;
        print("hit ", target.id, " ", r.x, " ", r.y, " ", r.w, " ", r.h);
    }
    browser::present(scene);
}
