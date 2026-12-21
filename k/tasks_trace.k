import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kui from "./kui";
import task_data;
import std;

fn trace_create() {
    var b = kui::AgentTasks { tab: kui::TaskTab.Done, empty: true, .. };
    let names = ["　 ", "　发布 计划 🌿  ", " A ", "B", "　"];
    let projects = ["Unused", "Platform", "Other", "Platform", "Other"];
    for j in names.len {
        let start = b.events.len;
        let made = b.create_task(names[j], projects[j]);
        for n in start..b.events.len {
            match b.events[n] {
                CreateTask e => {
                    let task = b.tasks[e.task];
                    print("create ", b.task_text(task.id), " ", b.task_text(task.title), " ", b.task_text(b.projects[task.project]), " ", b.task_text(task.status_text));
                    for k in task.total {
                        let step = b.steps[task.steps + k];
                        print(if step.done { 1 } else { 0 }, " ", b.task_text(step.label));
                    }
                },
                _ => { assert(false); },
            }
        }
        print(b.projects.len, " ", b.tasks.len, " ", if b.tab == kui::TaskTab.Done { 1 } else { 0 }, " ", if b.empty { 1 } else { 0 }, " ", if b.inspector { 1 } else { 0 }, " ", b.events.len);
        for i in b.visible { print(b.task_text(b.tasks[i].id), " ", if b.selected == i { 1 } else { 0 }); }
    }
}
fn main() {
    trace_create();
    for seed in 16 {
        var b = kui::AgentTasks { .. };
        task_data::sample(b);
        var x = seed + 1;
        for tick in 64 {
            x = (x * 48271) % 2147483647;
            let i = x % b.tasks.len;
            let op = (x / 11) % 12;
            if op == 0 { let ok = b.change_status(i, true); }
            else if op < 4 { let ok = b.change_status(i, false); }
            else if op < 7 { let ok = b.approve_task(i); }
            else { let ok = b.toggle_step(i, op - 7); }
            b.tab = if tick % 2 == 0 { kui::TaskTab.Active } else { kui::TaskTab.Done };
            b.group_by = if tick % 4 < 2 { kui::TaskGroupBy.Project } else { kui::TaskGroupBy.Status };
            b.visible_groups();
            print(b.active_task_count(), " ", b.total_needs_count(), " ", b.events.len, " ", b.groups.len);
            for g in b.groups {
                print(g.key, " ", g.count);
                for j in g.count {
                    let t = b.tasks[b.visible[g.start + j]];
                    let status = match t.status { Planning => 0, Running => 1, Paused => 2, Done => 3, Cancelled => 4 };
                    print(b.task_text(t.id), " ", status, " ", t.task_needs(), " ", t.completed, " ", t.total, " ", (t.task_progress() * 10000) as! i64);
                }
            }
        }
    }
}
