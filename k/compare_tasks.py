"""Run identical operation streams against K and extracted Rust task methods."""
from pathlib import Path
import subprocess
import tempfile
from itertools import zip_longest

HERE = Path(__file__).resolve().parent
src = (HERE.parent/"registry/src/components/agent_tasks.rs").read_text()


def extract(name):
    start = src.index(name)
    depth = 0
    for i in range(src.index("{", start), len(src)):
        depth += int(src[i]=="{") - int(src[i]=="}")
        if not depth:
            return src[start:i+1]
    raise ValueError(name)


reference = ["#![allow(dead_code)]", "type SharedString = std::sync::Arc<str>;"]
for name in ("TaskStatus","TaskTab","TaskGroupBy","TaskAskKind","TaskRingTone"):
    reference += ["#[derive(Clone,Copy,Default,PartialEq,Eq)]", extract("pub enum "+name+" {")]
for name in ("TaskStep","TaskAsk","TaskDecided","AgentTask"):
    reference += ["#[derive(Clone)]",extract("pub struct "+name+" {"),extract("impl "+name+" {")]
reference += [extract("pub enum AgentTasksEvent {"),extract("fn sample_tasks()"),"""
use std::time::Instant;
enum TreeFocusTarget {Task(SharedString)}
#[derive(Default)]
struct Shell(bool);
impl Shell {
    fn update(&mut self,cx:&mut Context<Screen>,f:impl FnOnce(&mut Self,&mut Context<Screen>)){f(self,cx)}
    fn set_panel_open(&mut self,open:bool,_:&mut Context<Screen>){self.0=open;}
}
#[derive(Default)]
struct Screen {
    shell:Shell,folded_groups:Vec<SharedString>,selected_id:Option<SharedString>,
    active_inspector_tab:usize, tree_cursor:Option<TreeFocusTarget>,
    fresh_task:Option<(SharedString,Instant)>,announcement:SharedString,

    tasks: Vec<AgentTask>, projects: Vec<SharedString>, tab: TaskTab,
    group_by: TaskGroupBy, empty: bool
}
struct Context<T>(usize, std::marker::PhantomData<T>);
impl<T> Context<T> {
    fn notify(&mut self) {}
    fn emit(&mut self,event:AgentTasksEvent) {
        if let AgentTasksEvent::CreateTask(task)=event {
            println!("create {} {} {} {}",task.id,task.title,task.project,task.status_text);
            for step in task.steps {println!("{} {}",step.done as u8,step.label);}
        }
        self.0+=1;
    }
}
impl Screen {"""]
for method in ("create_task","toggle_step","pause_or_resume_task","cancel_task","approve_task",
               "visible_groups","active_task_count","total_needs_count"):
    reference.append(extract("pub fn "+method+"("))
reference.append("""}
fn main() {
    let mut b=Screen{tab:TaskTab::Done,empty:true,..Default::default()};
    let mut cx=Context(0,std::marker::PhantomData);
    for (title,project) in [("　 ","Unused"),("　发布 计划 🌿  ","Platform"),(" A ","Other"),("B","Platform"),("　","Other")] {
        b.create_task(title,project,&mut cx);
        println!("{} {} {} {} {} {}",b.projects.len(),b.tasks.len(),b.tab as u8,b.empty as u8,b.shell.0 as u8,cx.0);
        for (_,rows) in b.visible_groups() {
            for i in rows {println!("{} {}",b.tasks[i].id,u8::from(Some(&b.tasks[i].id)==b.selected_id.as_ref()));}
        }
    }
    for seed in 0..16i64 {
        let mut s=Screen{tasks:sample_tasks(),projects:vec![],tab:TaskTab::Active,
                         group_by:TaskGroupBy::Project,empty:false,..Default::default()};
        for t in &s.tasks {
            if !s.projects.contains(&t.project) { s.projects.push(t.project.clone()); }
        }
        let mut cx=Context(0,std::marker::PhantomData);
        let mut x=seed+1;
        for tick in 0..64 {
            x=x*48271%2147483647;
            let id=s.tasks[x as usize%s.tasks.len()].id.clone();
            match x/11%12 {
                0=>s.cancel_task(&id,&mut cx),
                1..=3=>s.pause_or_resume_task(&id,&mut cx),
                4..=6=>s.approve_task(&id,&mut cx),
                op=>s.toggle_step(&id,op as usize-7,&mut cx),
            }
            s.tab=if tick%2==0 {TaskTab::Active} else {TaskTab::Done};
            s.group_by=if tick%4<2 {TaskGroupBy::Project} else {TaskGroupBy::Status};
            let groups=s.visible_groups();
            println!("{} {} {} {}",s.active_task_count(),s.total_needs_count(),cx.0,groups.len());
            for (key,indices) in groups {
                let k=if s.group_by==TaskGroupBy::Project {
                    s.projects.iter().position(|p|p==&key).unwrap()
                } else {
                    ["Running","Waiting on you","Queued","Done"].iter().position(|p|*p==&*key).unwrap()
                };
                println!("{} {}",k,indices.len());
                for i in indices {
                    let t=&s.tasks[i];
                    let (done,total)=t.step_counts();
                    println!("{} {} {} {} {} {}",t.id,t.status as u8,t.needs_count(),
                             done,total,(t.progress()*10000.) as i64);
                }
            }
        }
    }
}""")

with tempfile.TemporaryDirectory() as folder:
    root = Path(folder)
    rust = root/"reference.rs"
    rust.write_text("\n".join(reference))
    compiler = Path.home()/".rustup/toolchains/1.98.1-aarch64-apple-darwin/bin/rustc"
    subprocess.run([compiler if compiler.exists() else "rustc","--edition=2024",rust,"-o",root/"rust"],check=True)
    subprocess.run(["k","build","tasks_trace.k","-o",root/"tasks"],cwd=HERE,check=True)
    outputs = [subprocess.check_output([root/name],text=True).splitlines() for name in ("rust","tasks")]
    for i,(expected,actual) in enumerate(zip_longest(*outputs)):
        if expected!=actual:
            raise SystemExit(f"Trace line {i+1}, Rust {expected!r}, K {actual!r}")
    print("AgentTasks vs Rust passed 5 creation attempts and 1024 transitions,",len(outputs[0]),"trace lines")
