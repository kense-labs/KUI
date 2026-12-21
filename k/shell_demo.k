namespace shell_demo;
import kgpui;
import kui;
import inbox_data;
import std;
fn init_inbox_sample(b: kui::AgentInbox&) {
    b.init_inbox(inbox_data::items);
    for name in ["ingest-design.md", "load-test-results.csv"] {
        let key = b.catalog_index(inbox_data::items, name);
        assert(key >= 0);
        b.panes.push(key);
    }
}
fn profile(s: kui::AppShell) -> kui::ShellPreset {
    if s.chat { return kui::AppShellPreset.Chat.preset(); }
    kui::AppShellPreset.Agent.preset()
}
struct Screen { page: i64 = 2, open: bool = true, changes: i64 }
fn draw(board: kui::AgentTasks&, inbox: kui::AgentInbox&, work: kui::WorkArea&, shell: kui::AppShell, f: kui::ShellFrame, host: Screen, scene: kgpui::Scene&, targets: kui::ShellTarget[>..<]&, query: const u8[:] = "", draft: const u8[:] = "") {
    targets.clear();
    let config = profile(shell);
    let count = if board.tasks.len > 0 { inbox.open_count() } else { -1 };
    let t = kui::theme(false);
    let page = f.page;
    let panel = f.panel;
    shell.shell_background(f, scene, t);
    if board.tasks.len > 0 && host.page == 1 {
        inbox.paint_inbox(inbox_data::items, f, scene, targets, t);
        shell.shell_chrome(f, config, scene, targets, t, false, false, query, "Alex Morgan", "alex@fieldwork.co", true, count);
        return;
    }
    if board.tasks.len > 0 && host.page == 2 {
        board.paint_tasks(f, scene, targets, t, draft);
        shell.shell_chrome(f, config, scene, targets, t, false, false, query, "Alex Morgan", "alex@fieldwork.co", true, count);
        return;
    }
    let title = config.shell_route(host.page);
    kui::shell_label(scene, page, kgpui::Rect { page.x + 24, page.y + 62, page.w - 48, 36 }, t.foreground, title, 24);
    let rows = ["Review updates", "Prepare weekly report", "Plan next steps"];
    for i in rows.len {
        let r = kgpui::Rect { page.x + 24, page.y + 124 + 58 * i, page.w - 48, 48 };
        if r.w <= 0 { continue; }
        scene.draw(page, r, t.muted, kgpui::Paint.Fill { 8 });
        kui::shell_label(scene, page, kgpui::Rect { r.x + 12, r.y, r.w - 24, r.h }, t.foreground, rows[i]);
    }
    if panel.w > 0 {
        work.paint_work(shell, f, scene, targets, t);
        if shell.layout == kui::AppShellLayout.Flat {
            kui::shell_label(scene, f.viewport, kgpui::Rect { panel.x + 12, f.viewport.y, panel.w - 68, 48 }, t.foreground, kui::tab_title(work.tabs[work.active], false), 13);
        }
    }
    shell.shell_chrome(f, config, scene, targets, t, false, false, query, "Alex Morgan", "alex@fieldwork.co", true, count);
}
fn action(board: kui::AgentTasks&, inbox: kui::AgentInbox&, work: kui::WorkArea&, shell: kui::AppShell&, f: kui::ShellFrame, events: kgpui::Emitter<Screen, kui::AppShellEvent>&, hosts: kgpui::Store<Screen>&, id: i64, draft: const u8[:] = "") {
    if id >= kui::inbox_controls && board.tasks.len > 0 && shell.active == 1 && shell.menu.open == 0 {
        let last_close = inbox.panes.len == 1 && id == kui::inbox_tabs + 1;
        let changed = inbox.inbox_action(inbox_data::items, id, draft, kui::inbox_separate(f));
        if changed && ((last_close && shell.panel_open) || (inbox.task_pane && !shell.panel_open)) {
            shell.activate_shell(events, f, 2, profile(shell).items.len);
        }
        if shell.panel_open && f.viewport.w >= 860 { inbox.task_pane = false; }
        for event in inbox.events {
            match event {
                Later item => {
                    inbox.announcement.clear();
                    inbox.announcement.append(str("Later. Next: ", inbox_data::items[inbox.selected].question));
                },
                _ => {},
            }
        }
        inbox.events.clear();
        if changed && inbox.announcement.len > 0 { inbox.compact_inbox(); }
    }
    else if id >= kui::task_controls && board.tasks.len > 0 && shell.active == 2 && shell.menu.open == 0 {
        board.inspector = false;
        let changed = board.task_action(id, draft);
        if changed && board.inspector && !shell.panel_open {
            shell.activate_shell(events, f, 2, profile(shell).items.len);
        }
        let config = profile(shell);
        for event in board.events {
            match event {
                OpenInbox item => {
                    let title = board.task_text(board.tasks[item.task].title);
                    for i in inbox_data::items.len {
                        if inbox_data::items[i].task == title && !inbox.states[i].done {
                            inbox.tab = kui::InboxTab.Open;
                            inbox.refresh_inbox();
                            assert(inbox.select_inbox(i, true));
                            inbox.events.clear();
                            break;
                        }
                    }
                },
                Navigate route => {
                    for index in config.items.len {
                        if config.items[index].label == board.task_text(route.route) {
                            shell.activate_shell(events, f, 10 + index, config.items.len);
                            break;
                        }
                    }
                },
                _ => {},
            }
        }
        board.events.clear();
    }
    else if id == kui::changelog { work.work_action(shell, events, kui::open_tool + 5); shell.mobile = false; }
    else if id >= kui::new_work_tab && shell.menu.open == 0 { work.work_action(shell, events, id); }
    else { shell.activate_shell(events, f, id, profile(shell).items.len); }
    let n = events.deliver(hosts) { screen, event =>
        match event {
            Navigate item => { screen.page = item.index; },
            PanelOpen panel => { screen.open = panel.open; },
            _ => {},
        }
        screen.changes++;
    };
}
fn resolve(binding: kui::ShellBinding<Screen>&, hosts: kgpui::Store<Screen>&) -> Screen {
    var dirty: i64[>..<] = [];
    hosts.flush(dirty);
    var result = Screen { .. };
    let ok = binding.resolve_page(hosts) { value => result = value; };
    assert(ok);
    result
}

fn available(panel: kui::PanelBinding<Screen>&, hosts: kgpui::Store<Screen>&) -> bool {
    panel.resolve_panel(hosts) { value => value.page != 3 }
}
