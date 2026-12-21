import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.desktop;
import kui from "./kui";
import shell_demo;
import inbox_data;
import task_native;
import task_data;
import font;
import accessibility from "./hosts/accessibility";
import shaping from "./hosts/shaping";
import gfx;
import ui;
import os;
import std;

fn main() {
    let argv = args();
    let smoke = argv.len == 2 && (argv[1] == "--smoke" || argv[1] == "--tasks-smoke");
    let start_width = if argv.len > 1 && (argv[1] == "--tasks" || argv[1] == "--tasks-smoke") { 1440 } else { 1100 };
    assert(if smoke { gfx::open_headless(start_width, 640) } else { gfx::open("KUI / AppShell", start_width, 640, 0) });
    defer gfx::close();
    let ax = accessibility::connect("KUI / AppShell", smoke);
    defer accessibility::disconnect(ax);
    let ctx = font::create();
    assert(ctx.id != 0);
    defer ui::destroy(ctx);
    var labels = shaping::Labels { font: shaping::make_font(font::data(), 14), .. };
    defer labels.dispose_labels();
    var images = desktop::Images { .. };
    defer { images.evict(true); }
    var shell = kui::AppShell { active: 2, .. };
    var inbox = kui::AgentInbox { .. };
    shell_demo::init_inbox_sample(inbox);
    var board = kui::AgentTasks { .. };
    var work = kui::WorkArea { .. };
    if argv.len > 1 && (argv[1] == "--tasks" || argv[1] == "--tasks-smoke") { task_data::sample(board); }
    if argv.len > 1 && argv[1] == "--flat" { shell.layout = kui::AppShellLayout.Flat; }
    if argv.len > 1 && argv[1] == "--chat" { shell.chat = true; shell.active = 0; }
    var hosts = kgpui::Store<shell_demo::Screen> { .. };
    var events = kgpui::Emitter<shell_demo::Screen, kui::AppShellEvent> { .. };
    var binding = kui::ShellBinding<shell_demo::Screen> { .. };
    let handle = hosts.create(shell_demo::Screen { page: shell.active, .. });
    assert(binding.bind_page(events, hosts, handle, 1));
    var panel = kui::PanelBinding<shell_demo::Screen> { .. };
    assert(panel.bind_panel(hosts, handle, 1));
    defer panel.unbind_panel(hosts);
    defer binding.unbind(events, hosts);
    var scene = kgpui::Scene { .. };
    var targets: kui::ShellTarget[>..<] = [];
    let start = clock_ns();
    var frame = 0;
    var pressed = 0;
    var last = -500;
    var last_id = 0;
    var first: u8[>..<] = [];
    var screen = shell_demo::Screen { .. }; var dirty = true;
    var editor = kgpui::Editor { .. };
    assert(editor.load_text(""));
    var text = kgpui::TextLayout { .. };
    var field = kui::Field { focused: true, .. };
    var line = shaping::Line { font: shaping::make_font(font::data(), 14), .. };
    defer line.dispose();
    let config = shell_demo::profile(shell);
    var address = kgpui::Editor { .. };
    assert(address.load_text(""));
    var address_field = kui::Field { .. };
    var address_text = kgpui::TextLayout { .. };
    var saved_task:  u8[>..<] = [];
    var saved_reply: u8[>..<] = [];
    var reading = false;
    var folder = kgpui::Editor { .. };
    assert(folder.load_text(""));
    var folder_field = kui::Field { .. };
    var folder_text = kgpui::TextLayout { .. };
    var draft = kgpui::Editor { .. };
    assert(draft.load_text(""));
    var task_field = kui::Field { .. };
    var task_text = kgpui::TextLayout { .. };
    var mouse_x: f32 = 0;
    while gfx::frame() {
        ui::input_from_gfx(ctx);
        let now = (clock_ns() - start) / 1000000;
        let size = gfx::screen_size();
        let v = kgpui::Rect { 0, 0, size.x, size.y };
        let f = shell.shell_frame(v, shell_demo::available(panel, hosts), now, smoke);
        let was_search = shell.menu.open == kui::command_menu;
        let was_task = task_field.focused || folder_field.focused;
        let was_composing = board.composing_task;
        let was_choosing = board.choosing_project;
        let before = board.tasks.len;
        let press = accessibility::poll(ax);
        if press != 0 {
            shell_demo::action(board, inbox, work, shell, f, events, hosts, press, draft.text);
            dirty = true;
        }
        let was_address = address_field.focused;
        if accessibility::receive(ax, if reading { kui::inbox_reply } else { kui::task_input }, draft) { folder_field.focused = false; task_field.focused = true; dirty = true; }
        if accessibility::receive(ax, kui::inbox_search, folder) { folder_field.focused = true; task_field.focused = false; dirty = true; }
        if accessibility::receive(ax, kui::address_input, address) { address_field.focused = true; dirty = true; }
        if accessibility::receive(ax, kui::command_input, editor) { shell.menu.selected = 0; dirty = true; }
        for e in gfx::events() {
            if e.kind == gfx::EVENT_MOUSE_MOTION || e.kind == gfx::EVENT_MOUSE_BUTTON { mouse_x = e.x; }
            if reading && e.kind == gfx::EVENT_MOUSE_WHEEL && shell.menu.open == 0 && !shell.mobile && mouse_x >= f.page.x {
                inbox.scroll_inbox(f, mouse_x, -32 * e.y); dirty = true;
            } else if e.kind == gfx::EVENT_MOUSE_WHEEL && board.tasks.len > 0 && shell.active == 2 && shell.menu.open == 0 && !shell.mobile && mouse_x >= f.page.x {
                board.scroll_tasks(f, mouse_x, -32 * e.y); dirty = true;
            } else if e.kind == gfx::EVENT_MOUSE_WHEEL && mouse_x < f.side.w {
                shell.scroll_nav(f, config, -32 * e.y);
                dirty = true;
            }
            if shell.menu.open == 0 && !shell.mobile && ((shell.active == 2 && board.composing_task) || reading) {
                let mouse = e.kind == gfx::EVENT_MOUSE_BUTTON && e.button == gfx::MOUSE_LEFT;
                if mouse || (folder_field.dragging && e.kind == gfx::EVENT_MOUSE_MOTION) || e.kind == gfx::EVENT_FOCUS_LOST {
                    let inside = kgpui::inside(folder_field.bounds, e.x, e.y);
                    if inside || folder_field.focused || folder_field.dragging {
                        if folder_text.revision != folder.revision || folder_text.lines.len == 0 { assert(line.measure(ctx, folder_text, folder, 20)); }
                        let moved = folder_field.locate(folder, folder_text, kgpui::Input { x: e.x, y: e.y, down: mouse && e.down, up: mouse && !e.down, cancel: e.kind == gfx::EVENT_FOCUS_LOST, .. });
                        dirty = true;
                        if inside { task_field.focused = false; pressed = 0; continue; }
                    }
                } else if folder_field.focused && (e.kind == gfx::EVENT_TEXT || e.kind == gfx::EVENT_KEY) {
                    if e.kind == gfx::EVENT_KEY && e.down && !folder.composing && (e.scancode == gfx::scancode("Return") || e.scancode == gfx::scancode("Escape")) { folder_field.focused = false; dirty = true; continue; }
                    if e.kind != gfx::EVENT_KEY || e.scancode != gfx::scancode("K") || (e.mods & (gfx::MOD_CTRL | gfx::MOD_GUI)) == 0 {
                        if desktop::edit(folder, e, true) { dirty = true; }
                        continue;
                    }
                }
                if mouse || (task_field.dragging && e.kind == gfx::EVENT_MOUSE_MOTION) || e.kind == gfx::EVENT_FOCUS_LOST {
                    let inside = kgpui::inside(task_field.bounds, e.x, e.y);
                    if inside || task_field.focused || task_field.dragging {
                        if task_text.revision != draft.revision || task_text.lines.len == 0 { assert(line.measure(ctx, task_text, draft, 20)); }
                        let moved = task_field.locate(draft, task_text, kgpui::Input { x: e.x, y: e.y, down: mouse && e.down, up: mouse && !e.down, cancel: e.kind == gfx::EVENT_FOCUS_LOST, .. });
                        dirty = true;
                        if inside { pressed = 0; continue; }
                    }
                } else if task_field.focused && (e.kind == gfx::EVENT_TEXT || e.kind == gfx::EVENT_KEY) {
                    if e.kind == gfx::EVENT_KEY && e.down && !draft.composing && (e.scancode == gfx::scancode("Return") || e.scancode == gfx::scancode("Escape")) {
                        if reading {
                            if e.scancode == gfx::scancode("Escape") { task_field.focused = false; }
                            else if !inbox.clear_reply { shell_demo::action(board, inbox, work, shell, f, events, hosts, kui::inbox_controls + 6, draft.text); }
                        } else if board.tasks.len == before {
                            let command = if e.scancode == gfx::scancode("Return") { kui::task_create } else { kui::task_key + 10 };
                            shell_demo::action(board, inbox, work, shell, f, events, hosts, command, draft.text);
                        }
                        dirty = true;
                        continue;
                    }
                    if e.kind != gfx::EVENT_KEY || e.scancode != gfx::scancode("K") || (e.mods & (gfx::MOD_CTRL | gfx::MOD_GUI)) == 0 {
                        if desktop::edit(draft, e, true) { dirty = true; }
                        continue;
                    }
                }
            }
            if e.kind == gfx::EVENT_KEY && e.down {
                let key = e.scancode;
                if key == gfx::scancode("K") && (e.mods & (gfx::MOD_CTRL | gfx::MOD_GUI)) != 0 {
                    shell_demo::action(board, inbox, work, shell, f, events, hosts, kui::command_menu);
                    dirty = true;
                    continue;
                }
                if reading && shell.menu.open == 0 && !shell.mobile && (e.mods & (gfx::MOD_CTRL | gfx::MOD_GUI)) == 0 {
                    if key == gfx::scancode("R") || key == gfx::scancode("/") { task_field.focused = true; dirty = true; continue; }
                    for j in kui::inbox_keys.len {
                        if key == gfx::scancode(kui::inbox_keys[j]) {
                            shell_demo::action(board, inbox, work, shell, f, events, hosts, kui::inbox_controls + j, draft.text);
                            dirty = true;
                        }
                    }
                }
                if board.tasks.len > 0 && shell.active == 2 && shell.menu.open == 0 && !shell.mobile && (e.mods & (gfx::MOD_CTRL | gfx::MOD_GUI)) == 0 {
                    if key == gfx::scancode("C") || key == gfx::scancode("N") {
                        shell_demo::action(board, inbox, work, shell, f, events, hosts, kui::task_open);
                        task_field.focused = true;
                        dirty = true;
                        continue;
                    }
                    for j in kui::task_keys.len {
                        if key == gfx::scancode(kui::task_keys[j]) {
                            shell_demo::action(board, inbox, work, shell, f, events, hosts, kui::task_key + j);
                            dirty = true;
                        }
                    }
                }
                if shell.menu.open != 0 {
                    dirty = true;
                    let results = config.shell_results(editor.text);
                    if key == gfx::scancode("Escape") { shell_demo::action(board, inbox, work, shell, f, events, hosts, kui::dismiss_menu); continue; }
                    if key == gfx::scancode("Down") || key == gfx::scancode("Up") {
                        shell.menu.menu_move(results, key == gfx::scancode("Up"));
                        continue;
                    }
                    if key == gfx::scancode("Return") {
                        shell_demo::action(board, inbox, work, shell, f, events, hosts, shell.menu.menu_option(results));
                        continue;
                    }
                }
            }
            if shell.menu.open == kui::command_menu {
                if e.kind == gfx::EVENT_KEY || e.kind == gfx::EVENT_TEXT || e.kind == gfx::EVENT_FOCUS_LOST {
                    if desktop::edit(editor, e, true) { shell.menu.selected = 0; dirty = true; }
                }
                if e.kind == gfx::EVENT_MOUSE_BUTTON || e.kind == gfx::EVENT_MOUSE_MOTION {
                    let mouse = e.kind == gfx::EVENT_MOUSE_BUTTON && e.button == gfx::MOUSE_LEFT;
                    if field.dragging || (mouse && kgpui::inside(field.bounds, e.x, e.y)) {
                        if text.revision != editor.revision { assert(line.measure(ctx, text, editor, 20)); }
                        let changed = field.locate(editor, text, kgpui::Input { x: e.x, y: e.y, down: mouse && e.down, up: mouse && !e.down, .. });
                        dirty = true;
                        continue;
                    }
                }
            }
            if shell.menu.open == 0 {
                let mouse = e.kind == gfx::EVENT_MOUSE_BUTTON && e.button == gfx::MOUSE_LEFT;
                if mouse || (address_field.dragging && e.kind == gfx::EVENT_MOUSE_MOTION) || e.kind == gfx::EVENT_FOCUS_LOST {
                    let inside = kgpui::inside(address_field.bounds, e.x, e.y);
                    if inside || address_field.focused || address_field.dragging {
                        if address_text.revision != address.revision || address_text.lines.len == 0 { assert(line.measure(ctx, address_text, address, 20)); }
                        let changed = address_field.locate(address, address_text, kgpui::Input { x: e.x, y: e.y, down: mouse && e.down, up: mouse && !e.down, cancel: e.kind == gfx::EVENT_FOCUS_LOST, .. });
                        dirty = true;
                        if inside { pressed = 0; continue; }
                    }
                } else if address_field.focused {
                    if e.kind == gfx::EVENT_KEY && e.down && e.scancode == gfx::scancode("Escape") { address_field.focused = false; dirty = true; }
                    else if desktop::edit(address, e, true) { dirty = true; }
                }
            }
            if e.kind == gfx::EVENT_MOUSE_BUTTON || shell.drag != 0 { dirty = true; }
            if e.kind == gfx::EVENT_MOUSE_BUTTON && e.button == gfx::MOUSE_LEFT {
                let id = kui::shell_hit(targets, e.x, e.y);
                if e.down {
                    pressed = id;
                    if id == 5 || id == 6 {
                        let resized = shell.start_resize(f, id - 4, e.x, last_id == id && now - last < 350);
                        last_id = id; last = now;
                    }
                } else {
                    if id != 0 && pressed == id && shell.drag == 0 { shell_demo::action(board, inbox, work, shell, f, events, hosts, id, draft.text); }
                    shell.drag = 0; pressed = 0;
                }
            } else if e.kind == gfx::EVENT_MOUSE_MOTION { shell.drag_shell(e.x); }
            else if e.kind == gfx::EVENT_FOCUS_LOST { shell.drag = 0; pressed = 0; }
        }
        if smoke && board.tasks.len == 0 && frame == 1 && ax == 0 { shell_demo::action(board, inbox, work, shell, f, events, hosts, kui::shell_hit(targets, 60, 120)); }
        if smoke && board.tasks.len == 0 && frame == 2 { shell_demo::action(board, inbox, work, shell, f, events, hosts, 2); }
        let next_reading = board.tasks.len > 0 && shell.active == 1;
        if next_reading != reading {
            if next_reading { saved_task.clear(); saved_task.append(draft.text); assert(draft.load_text(saved_reply)); }
            else { saved_reply.clear(); saved_reply.append(draft.text); assert(draft.load_text(saved_task)); }
            reading = next_reading;
            task_field.focused = false;
        }
        if inbox.clear_reply && reading {
            assert(draft.load_text(""));
            inbox.clear_reply = false;
            task_field.focused = false;
        }
        if inbox.suggestion >= 0 && reading {
            assert(draft.load_text(inbox_data::items[inbox.selected].suggestions[inbox.suggestion]));
            inbox.suggestion = -1;
            task_field.focused = true;
        }
        if board.tasks.len > before { assert(draft.load_text("")); task_field.focused = true; }
        if (!was_composing && board.composing_task) || (was_choosing && !board.choosing_project) { task_field.focused = true; }
        let search = shell.menu.open == kui::command_menu;
        if search != was_search { field.dragging = false; }
        if dirty || smoke {
            screen = shell_demo::resolve(binding, hosts);
            scene.reset();
            let current = shell.shell_frame(v, shell_demo::available(panel, hosts), now, smoke);
            let animating_agents = board.animate_agents(now, smoke);
            task_native::measure_preview(board, labels.font);
            if reading { inbox.folder_query.clear(); inbox.folder_query.append(folder.text); }
            shell_demo::draw(board, inbox, work, shell, current, screen, scene, targets, editor.text, draft.text);
            task_field.bounds = kgpui::Rect { .. };
            for target in targets { if target.id == kui::task_input || target.id == kui::inbox_reply { task_field.bounds = target.rect; } }
            if task_field.bounds.w == 0 || shell.mobile {
                task_field.focused = false;
                task_field.dragging = false;
            } else {
                assert(line.measure(ctx, task_text, draft, 20));
                assert(task_field.paint_field(draft, task_text, scene, v, kui::theme(false), true));
                if draft.text.len == 0 {
                    let r = task_field.content_box();
                    kui::shell_label(scene, r, r, kui::theme(false).secondary, if reading { "Add a reply" } else { "Describe a task for the orchestrator…" }, 13);
                }
            }
            folder_field.bounds = kgpui::Rect { .. };
            for target in targets { if target.id == kui::inbox_search { folder_field.bounds = target.rect; } }
            if folder_field.bounds.w == 0 || shell.mobile {
                folder_field.focused = false;
                folder_field.dragging = false;
            } else {
                assert(line.measure(ctx, folder_text, folder, 20));
                assert(folder_field.paint_field(folder, folder_text, scene, v, kui::theme(false), true));
                if folder.text.len == 0 {
                    let r = folder_field.content_box();
                    kui::shell_label(scene, r, r, kui::theme(false).secondary, "Search folder", 13);
                }
            }
            address_field.bounds = kgpui::Rect { .. };
            for target in targets { if target.id == kui::address_input { address_field.bounds = target.rect; } }
            if address_field.bounds.w == 0 { address_field.focused = false; address_field.dragging = false; }
            else if address_field.focused || address.text.len > 0 {
                assert(line.measure(ctx, address_text, address, 20));
                assert(address_field.paint_field(address, address_text, scene, v, kui::theme(false), true));
            }
            if search {
                for target in targets { if target.id == kui::command_input { field.bounds = target.rect; } }
                assert(line.measure(ctx, text, editor, 20));
                assert(field.paint_field(editor, text, scene, v, kui::theme(false), true));
            }
            dirty = current.animating || animating_agents;
            if search { accessibility::field(ax, kui::command_input, "Search commands", editor, true, field.bounds); }
            else if task_field.bounds.w > 0 && !shell.mobile { accessibility::field(ax, if reading { kui::inbox_reply } else { kui::task_input }, if reading { "Inbox reply" } else { "Task description" }, draft, task_field.focused, task_field.bounds); }
            else { accessibility::field(ax, kui::address_input, "Search or enter URL", address, address_field.focused, address_field.bounds); }
            if !search && !shell.mobile { accessibility::field(ax, kui::inbox_search, "Search folder", folder, folder_field.focused, folder_field.bounds); }
            accessibility::update(ax, scene);
            assert(labels.prepare_labels(ctx, scene, 10000));
        }
        if (search || address_field.focused || task_field.focused || folder_field.focused) != (was_search || was_address || was_task) { gfx::text_input(search || address_field.focused || task_field.focused || folder_field.focused); }
        desktop::present(ctx, scene, v, images);
        if smoke && board.tasks.len > 0 {
            if frame == 1 { assert(board.selected == 2); }
            if frame == 2 { assert(board.tasks[2].task_done() && board.total_needs_count() == 4); }
            if frame == 3 {
                assert(board.visible.len == 3 && board.tab == kui::TaskTab.Done);
                assert(gfx::inject_key("End", true));
                frame++;
                continue;
            }
            if frame >= 4 {
                if frame == 4 { assert(board.selected == 9 && board.keyboard && gfx::inject_key("N", true)); }
                if frame == 5 { assert(task_field.focused && gfx::inject_text("  New brief  ")); }
                if frame == 6 { assert(draft.text == "  New brief  " && gfx::inject_key("Escape", true)); }
                if frame == 7 { assert(!board.composing_task && gfx::inject_key("C", true)); }
                if frame == 8 { assert(task_field.focused && draft.text == "  New brief  " && gfx::inject_key("Return", true)); }
                if frame == 9 {
                    assert(board.tasks.len == 12 && board.selected == 11 && board.tab == kui::TaskTab.Active);
                    assert(board.task_text(board.tasks[11].title) == "New brief" && draft.text.len == 0 && task_field.focused);
                    gfx::inject_mouse(60, 120, gfx::MOUSE_LEFT, true);
                    gfx::inject_mouse(60, 120, gfx::MOUSE_LEFT, false);
                }
                if frame == 10 { assert(reading && gfx::inject_key("2", true)); }
                if frame == 11 { assert(inbox.states[0].chosen == 1 && gfx::inject_key("R", true)); }
                if frame == 12 { assert(task_field.focused && gfx::inject_text("Reply")); }
                if frame == 13 { assert(draft.text == "Reply" && gfx::inject_key("Return", true)); }
                if frame == 14 {
                    assert(inbox.selected == 1 && inbox.inbox_text(inbox.states[0].label) == "SQS — Reply");
                    assert(draft.text.len == 0 && !task_field.focused);
                }
                if frame == 18 { assert(inbox.panes.len == 3 && inbox.active_pane == 2); }
                if frame == 21 { assert(folder_field.focused && task_field.bounds.w > 0 && !task_field.focused && gfx::inject_text("compose")); frame++; continue; }
                if frame == 22 {
                    assert(inbox.folder_query == "compose");
                    var rows = 0;
                    for target in targets { if target.id >= kui::inbox_cell { rows++; assert(target.id == kui::inbox_cell + 3); } }
                    assert(rows == 1); break;
                }
                if frame >= 14 {
                    if frame == 17 { assert(inbox.panes.len == 4 && inbox.panes[3] == 2); }
                    let clicks = [kui::inbox_controls + 23, kui::inbox_add_tab, kui::inbox_suggested + 2, kui::inbox_tabs + 7, kui::inbox_add_tab, kui::inbox_suggested + 3, kui::inbox_search];
                    var clicked = false;
                    for target in targets {
                        if target.id != clicks[frame - 14] { continue; }
                        let r = target.rect;
                        gfx::inject_mouse(r.x + 4, r.y + 4, gfx::MOUSE_LEFT, true);
                        gfx::inject_mouse(r.x + 4, r.y + 4, gfx::MOUSE_LEFT, false);
                        clicked = true;
                    }
                    assert(clicked);
                }
                frame++;
                continue;
            }
            let ids = [kui::task_row + 2, kui::task_controls + 5, kui::task_controls + 1];
            var found = false;
            for item in targets {
                if item.id == ids[frame] {
                    let r = item.rect;
                    gfx::inject_mouse(r.x + 4, r.y + 4, gfx::MOUSE_LEFT, true);
                    gfx::inject_mouse(r.x + 4, r.y + 4, gfx::MOUSE_LEFT, false);
                    found = true;
                }
            }
            assert(found);
            frame++;
        } else if smoke {
            let pixels = gfx::read_pixels(gfx::screen());
            if frame == 0 { first.append(pixels); if ax != 0 { assert(accessibility::press(ax, 11, "Inbox", 0)); } }
            if frame == 1 { assert(pixels != first && screen.page == 1); }
            if frame == 2 {
                assert(!screen.open && !shell.panel_open);
                gfx::inject_mouse(60, 568, gfx::MOUSE_LEFT, true);
                gfx::inject_mouse(60, 568, gfx::MOUSE_LEFT, false);
            }
            if frame == 3 { assert(search && gfx::inject_text("UsAg")); }
            if frame == 4 {
                assert(editor.text == "UsAg" && config.shell_results(editor.text).count == 1);
                assert(gfx::inject_key("Return", true));
            }
            if frame == 5 {
                assert(!search && screen.page == 6);
                gfx::inject_mouse(52, 32, gfx::MOUSE_LEFT, true);
                gfx::inject_mouse(52, 32, gfx::MOUSE_LEFT, false);
            }
            if frame == 6 {
                assert(shell.menu.open == kui::workspace_menu);
                gfx::inject_mouse(48, 136, gfx::MOUSE_LEFT, true);
                gfx::inject_mouse(48, 136, gfx::MOUSE_LEFT, false);
            }
            if frame == 7 {
                assert(shell.menu.workspace == 2 && shell.menu.open == 0);
                gfx::inject_mouse(1068, 26, gfx::MOUSE_LEFT, true);
                gfx::inject_mouse(1068, 26, gfx::MOUSE_LEFT, false);
            }
            if frame == 8 {
                assert(shell.panel_open);
                gfx::inject_mouse(824, 76, gfx::MOUSE_LEFT, true);
                gfx::inject_mouse(824, 76, gfx::MOUSE_LEFT, false);
            }
            if frame == 9 { assert(address_field.focused && gfx::inject_text("example.test")); }
            if frame == 10 {
                assert(address.text == "example.test");
                gfx::inject_mouse(824, 230, gfx::MOUSE_LEFT, true);
                gfx::inject_mouse(824, 230, gfx::MOUSE_LEFT, false);
            }
            if frame == 11 { assert(!address_field.focused && work.tabs.len == 1 && work.tabs[0] == 3); break; }
            frame++;
        }
    }
    if smoke && board.tasks.len > 0 { assert(frame == 22); print("AgentTasks and Inbox native approval, keyboard, creation and reply passed"); }
    else if smoke { assert(frame == 11); print("AppShell native navigation, inspector, command editor and workspace passed"); }
}
