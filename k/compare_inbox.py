"""Compare Inbox transitions with the Rust registry's pure functions."""
from pathlib import Path
import subprocess
import tempfile
from itertools import zip_longest

here = Path(__file__).resolve().parent
src = (here.parent/"registry/src/components/inbox.rs").read_text()
def section(start, stop):
    return src[src.index(start):src.index(stop,src.index(start))].rsplit("}",1)[0]+"}"

# Reuse the registry mutations verbatim, leaving out GPUI notifications and shell updates.
def fragment(start, stop, after):
    a=src.index(start,src.index(after))
    return src[a:src.index(stop,a)]

panels = "\n".join([
    section("enum PanelTab {","struct SentBanner {"),
    "struct Inspector { open_panel_tabs:Vec<PanelTab>, active_panel_tab:usize }",
    "impl Inspector { fn open(&mut self,name:SharedString){",
    fragment("if let Some(pos)", "self.shell", "fn open_artifact_tab("),
    "} fn close(&mut self,index:usize){",
    fragment("if index >=", "self.shell", "fn close_panel_tab("),
    fragment("} else if self.active_panel_tab", "cx.notify()", "fn close_panel_tab("),
    "} fn task(&mut self){",
    fragment("if !self", "cx.emit(", "fn select_item("),
    "} fn new_tab(&mut self){",
    fragment("this.open_panel_tabs.push(", "cx.notify()", "enum PanelTab").replace("this.", "self."),
    "} }",
])
reference = "\n".join([
    "#![allow(dead_code)]\ntype SharedString = std::sync::Arc<str>;",
    "#[derive(Clone,Copy,Debug,Default,PartialEq,Eq)]",
    section("pub enum InboxTab {","pub enum InboxStepState {"),
    section("fn visible_item_indices(","pub struct AgentInboxScreen {"),
    panels,
    section("fn default_inbox_items()", "fn default_inbox_tasks()"),
    """
fn main() {
    for seed in 0..16i64 {
        let mut items=default_inbox_items();
        let mut x=seed+1;
        for _ in 0..64 {
            x=x*48271%2147483647;
            let op=x%6;
            let open=visible_item_indices(&items, InboxTab::Open);
            let next=if op==0 || open.is_empty() {
                let done=visible_item_indices(&items, InboxTab::Done);
                if done.is_empty(){
                    Some(items[open[0]].id.clone())
                }else{
                    let id=items[done[(x/6) as usize%done.len()]].id.clone();
                    assert!(reopen_to_top(&mut items,&id));
                    Some(id)
                }
            }else{
                let item=&items[open[(x/6) as usize%open.len()]];
                let id=item.id.clone();
                if op==1 {
                    defer_to_end(&mut items,&id)
                }else{
                    let answer=match item.kind {
                        InboxItemKind::Approval if op==2=>InboxAnswer::Decline,
                        InboxItemKind::Approval=>InboxAnswer::Approve,
                        _=>InboxAnswer::Choice{option:item.default_option_id(),text:Some("回复 🌿".into())}
                    };
                    apply_decision(&mut items,&id,answer).unwrap().1
                }
            };
            println!("{}",next.as_deref().unwrap_or("-"));
            for item in &items {
                println!("{} {}",item.id,item.done.as_ref().map(|d|d.label.as_ref()).unwrap_or(""));
            }
        }
    }
    for seed in 0..16i64 {
        let mut inspector=Inspector{open_panel_tabs:vec![PanelTab::Task],active_panel_tab:0};
        let files=["ingest-design.md","load-test-results.csv","event-schema.json","staging"];
        let mut x=seed+1;
        for _ in 0..128 {
            x=x*48271%2147483647;
            let i=(x/8) as usize;
            let pos=i%inspector.open_panel_tabs.len();
            match x%8 {
                0=>inspector.task(),
                1=>inspector.new_tab(),
                2|3=>inspector.close(pos),
                4=>inspector.active_panel_tab=pos,
                _=>inspector.open(files[i%files.len()].into())
            }
            print!("{}",inspector.active_panel_tab);
            for tab in inspector.open_panel_tabs.iter(){
                print!(" {}",match tab {PanelTab::Task=>"task",PanelTab::NewTab=>"blank",PanelTab::Artifact(n)=>n.as_ref()});
            }
            println!();
        }
    }
}"""])

with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    rust=root/"reference.rs"
    rust.write_text(reference)
    compiler=Path.home()/".rustup/toolchains/1.98.1-aarch64-apple-darwin/bin/rustc"
    subprocess.run([compiler if compiler.exists() else "rustc","--edition=2024",rust,"-o",root/"rust"],check=True)
    subprocess.run(["k","build","inbox_trace.k","-o",root/"kui"],cwd=here,check=True)
    traces=[subprocess.check_output([root/name],text=True).splitlines() for name in ("rust","kui")]
    for i,(expected,actual) in enumerate(zip_longest(*traces)):
        if expected!=actual:
            raise SystemExit(f"Inbox line {i+1}, Rust {expected!r}, K {actual!r}")
    print("Inbox vs Rust passed 1024 decisions/defer/reopen and 2048 tab operations,",len(traces[0]),"trace lines")
