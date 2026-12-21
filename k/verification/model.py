"""Run TLC in a temporary directory and check seeded protocol faults."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
JAR = Path(os.environ.get("TLA2TOOLS_JAR", HERE.parents[2]/"kact/build/tla2tools.jar")).resolve()
JDK = Path("/opt/homebrew/opt/openjdk@21/bin/java")
JAVA = os.environ.get("JAVA") or (str(JDK) if JDK.exists() else "java")


def check(root, name, source, mutant=None):
    (root/f"{name}.tla").write_text(source)
    # TLC defaults to a second-resolution timestamp. Multiple fast models
    # and their counterexamples can otherwise collide in the same directory.
    state_dir = tempfile.mkdtemp(prefix=f"{name}-", dir=root)
    run = subprocess.run([JAVA, "-XX:+UseParallelGC", "-Xmx512m", "-cp", JAR, "tlc2.TLC",
                          "-metadir", state_dir, "-workers", "2", "-config", f"{name}.cfg", f"{name}.tla"],
                         cwd=root, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if mutant:
        if run.returncode and f"Invariant {mutant} is violated" in run.stdout:
            print(f"{name} mutation detected by {mutant}")
            return
    elif not run.returncode and "No error has been found" in run.stdout:
        print(name, next(line for line in reversed(run.stdout.splitlines()) if "distinct states found" in line))
        return
    raise SystemExit(run.stdout)


with tempfile.TemporaryDirectory() as folder:
    tmp = Path(folder)
    for name in ("Dispatch", "Lifecycle", "Attachment", "Executor", "Pool", "Priority", "Host", "Wake", "Splice", "Touch", "Transfer", "Reveal", "Events", "Tabs", "Accessibility", "AgentTasks", "Composer", "Inbox", "InboxTabs", "Visibility", "Reflow"):
        shutil.copy(HERE/f"{name}.cfg", tmp)
        body = (HERE/f"{name}.tla").read_text()
        check(tmp, name, body)
        if name == "Dispatch":
            release = body.index("Release(id) ==")
            broken = body[:release]+body[release:].replace("capture' = 0", "capture' = capture", 1)
            check(tmp, name, broken, "Released")
        elif name == "Lifecycle":
            broken = body.replace("IF h \\in Current THEN", "IF h[1] \\in live THEN")
            check(tmp, name, broken, "NoStaleFrames")
        elif name == "Attachment":
            broken = body.replace("msg[1] = owner /\\ msg[2] = revision","msg[1] = owner")
            check(tmp,name,broken,"NoStalePublication")
        elif name == "Executor":
            broken = body.replace("Append(Tail(ready),Head(ready))", "ready")
            check(tmp, name, broken, "BoundedWait")
        elif name == "Pool":
            broken = body.replace("pending < Capacity", "queued < Capacity")
            check(tmp, name, broken, "RepliesFit")
        elif name == "Priority":
            broken = body.replace("turn = 6", "turn = 7")
            check(tmp, name, broken, "BoundedWait")
            broken = body.replace(r"accept == j \notin cancelled", "accept == TRUE")
            check(tmp, name, broken, "NoCancelledPublication")
        elif name == "Host":
            broken = body.replace("preferJob' = TakeTimer", "preferJob' = FALSE")
            check(tmp, name, broken, "BoundedWait")
        elif name == "Wake":
            broken = body.replace("IF jobs+replies > 0", "IF jobs > 0")
            check(tmp, name, broken, "NoStrandedReply")
            broken = body.replace("running+posting < Workers", "running < Workers")
            check(tmp, name, broken, "WorkerLimit")
        elif name == "Splice":
            broken = body.replace("Anchor >= cut+removed", "Anchor > cut+removed")
            check(tmp, name, broken, "Matches")
        elif name == "Touch":
            broken = body.replace("~cancel /\\ ~pan", "~pan")
            check(tmp, name, broken, "NoAccidentalTap")
            broken = body.replace("THEN f ELSE 0", "THEN f ELSE captured")
            check(tmp, name, broken, "SingleCapture")
        elif name == "Transfer":
            for condition in ("sender = src", "receiver = dst", "hover = top"):
                before, check_release = body.split("LET deliver ==", 1)
                broken = before + "LET deliver ==" + check_release.replace(condition, "TRUE", 1)
                check(tmp, name, broken, "OnlyLive")
        elif name == "Events":
            check(tmp, name, body.replace("msg[1]=token", "TRUE", 1), "LiveSubscription")
            check(tmp, name, body.replace("target=generation", "TRUE", 1), "LiveEntity")
            check(tmp, name, body.replace("Head(inbox)", "IF remaining>1 THEN inbox[2] ELSE Head(inbox)"), "Ordered")
            broken = body.replace("generation,remaining,last,cutoff,checks>>",
                                  "generation,last,cutoff,checks>> /\\ remaining'=IF remaining>0 THEN remaining+1 ELSE 0")
            check(tmp, name, broken, "Deferred")
        elif name == "Reveal":
            check(tmp, name, body.replace("id = run", "id <= run"), "OnlyCurrent")
            check(tmp, name, body.replace(r"id = run /\ Active", "id = run"), "Frozen")
            check(tmp, name, body.replace("source' = 0", "source' = source"), "CleanStart")
        elif name == "Tabs":
            check(tmp, name, body.replace("active>n THEN n", "active>n THEN active"), "Valid")
            check(tmp, name, body.replace("IF seen # {} THEN", "IF seen # {} /\\ ~replace THEN"), "Unique")
            check(tmp, name, body.replace("active' \\in seen", "active'=active"), "Focused")
            check(tmp, name, body.replace("n=0 THEN FALSE", "n=0 THEN panel"), "Closed")
        elif name == "Accessibility":
            check(tmp, name, body.replace("node=press", "TRUE"), "CurrentAction")
            check(tmp, name, body.replace(r"node=press /\ enabled", "node=press"), "EnabledAction")
            check(tmp, name, body.replace("version=edit", "TRUE"), "CurrentEdit")
        elif name == "AgentTasks":
            check(tmp, name, body.replace("THEN completed-1", "THEN completed"), "ConsistentSteps")
            check(tmp, name, body.replace("pending' = <<>>", "pending' = pending"), "NoCancelledAsk")
            check(tmp, name, body.replace("Head(pending)", "pending[Len(pending)]"), "OrderedApproval")
        elif name == "Composer":
            check(tmp, name, body.replace("opened'=~opened /\\ menu'=FALSE", "opened'=~opened /\\ menu'=menu"), "ProjectMenu")
            check(tmp, name, body.replace("Len(saved)+1-i", "i"), "CreationOrder")
            check(tmp, name, body.replace("draft'=0", "draft'=draft"), "NoReplay")
            check(tmp, name, body.replace("<<i,saved[i]>>", "<<i,project>>", 1), "SameProject")
        elif name == "Inbox":
            check(tmp, name, body.replace("Append(Without(selected),selected)", "Append(order,selected)"), "Permutation")
            check(tmp, name, body.replace("Len(rest)=0 THEN 0", "Len(rest)=0 THEN selected"), "Selection")
            check(tmp, name, body.replace("front'=TRUE", "front'=FALSE"), "Placement")
        elif name == "InboxTabs":
            check(tmp, name, body.replace("IF seen # {}", "IF seen # {} /\\ Len(tabs)=Capacity"), "Unique")
            check(tmp, name, body.replace(r"THEN <<1>> ELSE", "THEN <<0>> ELSE"), "Closed")
            check(tmp, name, body.replace(r"THEN <<1>> \o tabs", "THEN Append(tabs,1)"), "Focused")
        elif name == "Reflow":
            check(tmp, name, body.replace(r"\cup {c}", r"\cup {b}"), "Progress")
            check(tmp, name, body.replace("(h..N)", "((h+1)..N)"), "Coverage")
        elif name == "Visibility":
            check(tmp, name, body.replace(r"Ready \cap pending", r"pending \ minimized"), "Drawable")
            check(tmp, name, body.replace(r"pending \ drawn'", r"pending \ {w}"), "Retained")
            check(tmp, name, body.replace(r"capture \ (m \cup o)", r"capture \ m"), "NoCapture")
