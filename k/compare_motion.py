"""Compare K control and AppShell traces with their registry implementations."""
from pathlib import Path
import subprocess
import math
import tempfile

HERE = Path(__file__).resolve().parent
src = HERE.parent/"registry/src"
family = (src/"primitives/family.rs").read_text()
switch = (src/"components/switch.rs").read_text()

def extract(source, name):
    start = source.index(name)
    opening = source.index("{",start)
    level = 0
    for pos in range(opening,len(source)):
        level += int(source[pos]=="{")-int(source[pos]=="}")
        if level==0:
            return source[start:pos+1]
    raise ValueError(name)

reveal = (src/"components/image_reveal.rs").read_text()
hash_body = reveal[reveal.index("let hash = col"):reveal.index("let sample = (hash")]
reference = "\n".join([
    extract(reveal, "pub enum RevealStatus"),
    extract(reveal, "fn accepts_update"),
    "fn grain(col:u32,row:u32)->u32 {", hash_body, "hash }",
    "use std::time::{Instant,Duration};",
    extract(family,"pub struct Slide"),
    "impl Slide {", extract(family,"pub(crate) fn sample(&self, now: Instant)"), "}",
    extract(family,"pub fn standard_ease"), extract(family,"fn cubic_out"),
    next(line for line in switch.splitlines() if line.startswith("const FADE:")),
    "struct Switch {checked:bool, fade_from:f32}",
    "impl Switch {",extract(switch,"fn tint("),"}",
    """
fn main() {
    let epoch=Instant::now();
    if std::env::args().len()>1 {
        let mut slide=Slide{from:0.,to:0.,velocity:0.,start:None,omega:5.236/0.16};
        use RevealStatus::*;
        for ms in 0..=2100 {
            let now=epoch+Duration::from_millis(ms);
            let to=match ms { 0=>0.8,45=>0.2,88|98=>0.7,357=>1.,_=>slide.to };
            if to!=slide.to {
                let (from,velocity,_)=slide.sample(now);
                slide=Slide{from,velocity,to,start:Some(now),omega:slide.omega};
            }
            let (x,v,active)=slide.sample(now);
            let status=match ms%4 {0=>Queued,1=>Generating,2=>Done,_=>Error};
            let valid=accepts_update(3,status,ms%5);
            println!("{x} {v} {} {} {}",grain((ms%32) as u32,(ms/32) as u32),u8::from(active),u8::from(valid));
        }
        return;
    }
    let mut slide=Slide{from:0.,to:0.,velocity:0.,start:None,omega:5.236/0.30};
    let mut s=Switch{checked:false,fade_from:0.};
    let mut since=epoch;
    for ms in 0..=2100 {
        let now=epoch+Duration::from_millis(ms);
        if matches!(ms,0|70|137|426) {
            let (from,velocity,_)=slide.sample(now);
            s.fade_from=s.tint(now.duration_since(since).as_secs_f32());
            s.checked=!s.checked;
            since=now;
            slide=Slide{from,velocity,to:u8::from(s.checked) as f32,start:Some(now),omega:slide.omega};
        }
        let (x,v,active)=slide.sample(now);
        let tint=s.tint(now.duration_since(since).as_secs_f32());
        println!("{x} {v} {tint} {}",u8::from(active));
    }
}"""])

def trace(command):
    output = subprocess.check_output(command,text=True,cwd=HERE)
    return [list(map(float,line.split())) for line in output.splitlines()]

with tempfile.TemporaryDirectory() as tmp:
    rust = Path(tmp)/"reference.rs"
    rust.write_text(reference)
    binary = Path(tmp)/"reference"
    compiler = Path.home()/".rustup/toolchains/1.98.1-aarch64-apple-darwin/bin/rustc"
    subprocess.run([compiler if compiler.exists() else "rustc",rust,"-o",binary],check=True)
    actual = trace(["k","--debug","switch_trace.k"])
    expected = trace([binary])
    assert len(actual)==len(expected)==2101
    peak=[0.0]*4
    for ms,(a,b) in enumerate(zip(actual,expected)):
        assert len(a)==len(b)==4
        for i,(x,y) in enumerate(zip(a,b)):
            error = abs(x-y)
            assert math.isfinite(error) and error <= [0.00001,0.00005,0.00001,0][i],(ms,i,x,y)
            peak[i]=max(peak[i],error)
    print("2101 Switch samples vs Rust, peak error (position, velocity, tint, active)",peak)

    actual = trace(["k","--debug","reveal_trace.k"])
    expected = trace([binary,"reveal"])
    assert len(actual)==len(expected)==2101
    for ms,(a,b) in enumerate(zip(actual,expected)):
        assert len(a)==len(b)==5 and a[2:]==b[2:], (ms,a,b)
        assert abs(a[0]-b[0])<=0.00001 and abs(a[1]-b[1])<=0.00005, (ms,a,b)
    print("2101 ImageReveal samples vs Rust: progress, velocity, grain, activity and job acceptance passed")

    counter = (src/"components/animated_counter.rs").read_text()
    rust.write_text("\n".join([
        "struct AnimatedCounter { value:f64, decimals:usize, prefix:String, suffix:String }",
        "impl AnimatedCounter {", extract(counter,"fn raw("), extract(counter,"fn formatted("), "}",
        extract(counter,"fn wheel_target("),
        """
        fn main(){
            for decimals in 0..7 {
                let mut c=AnimatedCounter { value:0., decimals, prefix:"$".into(), suffix:" USD".into() };
                for i in -256..257 {
                    c.value=i as f64/128.;
                    println!("{}",c.formatted());
                }
                for x in [0.005,1.005,2.675,999.995,2123456789012.25,1e-100,1e100,1e300] {
                    c.value=x;
                    println!("{}",c.formatted());
                }
            }
            for i in -101..102 {
                for digit in 0..10 {
                    println!("{} {}",wheel_target(i,digit,true),wheel_target(i,digit,false));
                }
            }
        }"""]))
    subprocess.run([compiler if compiler.exists() else "rustc",rust,"-o",binary],check=True)
    actual=subprocess.check_output(["k","--debug","counter_trace.k"],cwd=HERE,text=True).splitlines()
    expected=subprocess.check_output([binary],text=True).splitlines()
    assert len(actual)==len(expected)==5677
    for i,(a,b) in enumerate(zip(actual,expected)):
        assert a==b,(i,a,b)
    print("AnimatedCounter vs Rust passed 3647 formatted values and 2030 bidirectional wheel pairs")

    # Extract the actual Rust conditions and drag clamps. Exclude animation
    # timing from this comparison by asking K for reduced motion.
    shell = (src/"components/app_shell.rs").read_text()
    chrome = shell[shell.index("fn render_chrome("):]
    def section(first, after):
        start = chrome.index(first)
        return chrome[start:chrome.index(after,start)]

    rust.write_text("\n".join([
        """
        struct Shell {sidebar_width:f32, panel_width:f32, sidebar_collapsed:bool, panel_open:bool}
        impl Shell {
            fn targets(&self,width:f32,has_active_panel:bool) {
        """,
        section("let compact =", "let measure_cell"),
        section("let target_side_w =", "if !self.slides_ready"),
        section("let show_inline_side =", "let side_el ="),
        """
                println!("{} {} {target_side_w} {target_panel_w} {} {}",self.sidebar_width,
                         self.panel_width,u8::from(show_inline_side),u8::from(show_inline_panel));
            }
        }
        fn main() {
            for dx in [-1000.,-160.,-80.,-52.,-1.,0.,1.,80.,108.,160.,1000.] {
                let mut this=Shell{sidebar_width:272.,panel_width:360.,sidebar_collapsed:false,panel_open:true};
                let start_w=this.sidebar_width;
        """,
        section("this.sidebar_width = (start_w", ";")+";",
        "let start_w=this.panel_width;",
        section("this.panel_width = (start_w", ";")+";",
        """
                for width in [320.,679.75,680.,680.25,859.75,860.,860.25,1200.] {
                    for flags in 0..8 {
                        this.sidebar_collapsed=flags&1!=0;
                        this.panel_open=flags&2!=0;
                        this.targets(width,flags&4!=0);
                    }
                }
            }
        }"""]))
    subprocess.run([compiler if compiler.exists() else "rustc",rust,"-o",binary],check=True)
    expected=trace([binary])
    assert len(expected)==704
    native=Path(tmp)/"shell_trace"
    subprocess.run(["k","build","shell_trace.k","-o",native],cwd=HERE,check=True)
    for command in (["k","--debug","shell_trace.k"],[native]):
        actual=trace(command)
        assert len(actual)==len(expected)
        for i,(a,b) in enumerate(zip(actual,expected)):
            assert a==b,(i,a,b)
    print("AppShell vs Rust passed 704 drag, breakpoint and visibility combinations")

    # Exercise the actual Rust tab mutations with a notification-only host.
    # WorkTab ids are compared by tool, independent of the generated new-N id.
    choose = extract(shell,"fn open_suggested(")
    choose = choose[choose.index("if let Some(pos) = self.tabs"):]
    rust.write_text("\n".join([
        """#![allow(dead_code)]
        use std::marker::PhantomData;
        struct Context<T>(PhantomData<T>);
        impl<T> Context<T> {
            fn notify(&self) {}
            fn emit(&self,_:AppShellEvent) {}
        }
        enum AppShellEvent {PanelOpen(bool),OpenTool(Box<str>)}
        enum ProIcon {Globe}
        enum WorkTabKind {NewTab,Tool}
        struct WorkTab {id:Box<str>,title:Box<str>,icon:ProIcon,kind:WorkTabKind}
        fn tr<T>(_:&Context<T>,s:&'static str,_:&str)->&'static str {s}
        struct Shell {tabs:Vec<WorkTab>,active_tab:usize,panel_open:bool}
        impl Shell {
            fn choose(&mut self,key:&str,cx:&mut Context<Self>) {
                let (title,icon,kind)=(key.into(),ProIcon::Globe,WorkTabKind::Tool);
        """,choose,extract(shell,"fn add_new_tab("),extract(shell,"fn close_tab("),
        """
        }
        fn main(){
            let mut cx=Context(PhantomData);
            let mut seed=15485863usize;
            for _ in 0..64 {
                let mut shell=Shell{tabs:Vec::new(),active_tab:0,panel_open:true};
                shell.add_new_tab(&mut cx);
                for _ in 0..64 {
                    seed=(seed*48271)%2147483647;
                    let op=seed%14;
                    let index=(seed/14)%shell.tabs.len();
                    match op {
                        0=>shell.add_new_tab(&mut cx),
                        1..=7=>shell.choose(&op.to_string(),&mut cx),
                        8|9=>shell.active_tab=index,
                        _=>shell.close_tab(index,&mut cx),
                    }
                    let tools:String=shell.tabs.iter().map(|t| match t.kind {
                        WorkTabKind::NewTab=>'0',_=>t.id.chars().next().unwrap()
                    }).collect();
                    println!("{} {} {tools}",shell.active_tab,u8::from(shell.panel_open));
                }
            }
        }"""]))
    subprocess.run([compiler if compiler.exists() else "rustc",rust,"-o",binary],check=True)
    actual=subprocess.check_output(["k","--debug","tabs_trace.k"],cwd=HERE,text=True).splitlines()
    expected=subprocess.check_output([binary],text=True).splitlines()
    assert len(actual)==len(expected)==4096
    for i,(a,b) in enumerate(zip(actual,expected)):
        assert a==b,(i,a,b)
    print("AppShell tabs vs Rust passed 4096 transitions")
