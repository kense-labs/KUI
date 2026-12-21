namespace kui;
import tasks;
import shell;
import kgpui;
import std;

let task_new = 320000;
let task_input = 320001;
let task_project_menu = 320002;
let task_create = 320003;
let task_open = 320004;
let task_option = 320010;

fn composer_action(b: AgentTasks&, id: i64, draft: const u8[:]) -> bool {
    if id == task_new || id == task_open {
        b.composing_task = id == task_open || !b.composing_task;
        b.choosing_project = false;
        if b.composing_task { b.mobile_sheet = false; }
        return true;
    }
    if !b.composing_task { return false; }
    if id == task_project_menu { b.choosing_project = !b.choosing_project; return true; }
    if id >= task_option && id - task_option < b.projects.len && b.choosing_project {
        b.new_project = id - task_option;
        b.choosing_project = false;
        return true;
    }
    if id != task_create || b.new_project >= b.projects.len { return false; }
    let created = b.plan_task(draft, b.new_project);
    if created < 0 { return false; }
    b.choosing_project = false;
    b.reveal_cursor = true;
    b.detail_scroll = 0;
    true
}

fn paint_composer(b: AgentTasks&, scene: kgpui::Scene&, targets: ShellTarget[>..<]&, page: kgpui::Rect, y: f32, t: Theme, draft: const u8[:]) -> f32 {
    let x = page.x + 16;
    let width = page.w - 32;
    let narrow = width < 360;
    let buttons = if narrow { y + 40 } else { y };
    let box = kgpui::intersection(page, kgpui::Rect { x, y, if narrow { width } else { width - 192 }, 34 });
    if box.w > 0 && box.h > 0 { targets.push(ShellTarget { task_input, box }); }
    let left = x + width - 184;
    let project = kgpui::Rect { left, buttons, 108, 34 };
    let choose = kgpui::Rect { left + 114, buttons, 70, 34 };
    scene.draw(page, project, t.border, kgpui::Paint.Stroke { 7, 1 });
    let name = b.task_text(b.projects[b.new_project]);
    scene.shell_label(page, kgpui::Rect { left + 8, buttons, 92, 34 }, t.foreground, name, 13);
    scene.shell_button(targets, task_project_menu, kgpui::intersection(page, project), str("Project ", name), if b.choosing_project { 1 } else { 0 });
    let enabled = task_trim(draft).len > 0;
    scene.draw(page, choose, if enabled { t.foreground } else { t.secondary }, kgpui::Paint.Fill { 7 });
    scene.shell_label(page, kgpui::Rect { choose.x + 13, buttons, 56, 34 }, t.surface, "Create", 13);
    scene.shell_button(targets, task_create, kgpui::intersection(page, choose), "Create", -1, enabled);
    var bottom = buttons + 42;
    if b.choosing_project {
        for i in b.projects.len {
            let row = kgpui::Rect { left, bottom, 184, 30 };
            let label = b.task_text(b.projects[i]);
            scene.draw(page, row, if i == b.new_project { t.border } else { t.muted }, kgpui::Paint.Fill { 6 });
            scene.shell_label(page, kgpui::Rect { left + 10, bottom, 164, 30 }, t.foreground, label, 13);
            scene.shell_button(targets, task_option + i, kgpui::intersection(page, row), str("Choose ", label), if i == b.new_project { 1 } else { 0 });
            bottom += 32;
        }
    }
    bottom
}
