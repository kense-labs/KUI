import {createPainter,decodeText,run} from "./browser.js";
import {createLineMeter} from "./geometry.js";
const canvas=document.querySelector("canvas"), root=document.querySelector("main");
document.fonts.add(await new FontFace("KUI",'url("./LatinMedium.ttf")',{weight:"500"}).load());
const painter=createPainter(canvas,"500 14px KUI, system-ui");
const module=await WebAssembly.compileStreaming(fetch("./shell.wasm"));
const motion=matchMedia("(prefers-reduced-motion: reduce)");
const measure=createLineMeter("500 13px KUI, system-ui");
const previews=new Map();
let measured=-1;
let state=[], pending, pointer;
const nodes=new Map();
const search=document.createElement("input");
search.setAttribute("aria-label","Search commands");
search.placeholder="Search commands";
search.oninput=()=>draw(100034);
const workspace=100000, user=100001, palette=100002, dismiss=100003, field=100004;
const address=document.createElement("input");
address.setAttribute("aria-label","Search or enter URL");
address.placeholder="Search or enter URL";
address.autocomplete="off";
address.inputMode="url";
address.className="address";
const draft=document.createElement("input"), additions=[];
draft.placeholder="Describe a task for the orchestrator…";
draft.setAttribute("aria-label","Task description");
draft.className="address";
draft.autocomplete="off";
draft.oninput=()=>draw();
const newTask=320000, taskField=320001, createTask=320003, openTask=320004;
let inboxData="";
const reply=document.createElement("input");
reply.placeholder="Add a reply";
reply.setAttribute("aria-label","Inbox reply");
reply.className="address";
reply.autocomplete="off";
const folder=document.createElement("input");
folder.placeholder="Search folder";
folder.setAttribute("aria-label","Search folder");
folder.className="address";
folder.autocomplete="off";
folder.oninput=()=>draw();
let previousTrigger;
function draw(action=0,x=0,clicks=0) {
    cancelAnimationFrame(pending);
    const oldMenu=state[23];
    const args=[canvas.clientWidth,canvas.clientHeight,Math.floor(performance.now()),+motion.matches,action,Math.round(x),clicks,...state,measured,previews.get(measured)||"",inboxData,reply.value,folder.value,...additions,additions.length/2,draft.value,location.hash==="#tasks"?3:location.hash==="#chat"?2:+(location.hash==="#flat"),search.value];
    let output=run(module,args);
    // The first pass may request glyph edges. Commit only the rendered pass.
    if(output.startsWith("measure ")){
        const [,id,encoded,...units]=output.trim().split(" ");
        measured=Number(id);
        if(!previews.has(measured)) previews.set(measured,measure(decodeText(encoded),units.map(Number)));
        args[7+state.length]=measured;
        args[8+state.length]=previews.get(measured);
        output=run(module,args);
    }
    const [line,info,...commands]=output.trimEnd().split("\n");
    state=line.split(" ").map(Number);
    const inbox=commands.find(c=>c.startsWith("inbox "));
    if(inbox){
        const [,data,reset,count,note]=inbox.split(" ");
        canvas.dataset.openItems=count;
        if(note) document.querySelector('[role="status"]').textContent=decodeText(note);
        inboxData=data;
        if(+reset) reply.value="";
    }
    const suggestion=commands.find(c=>c.startsWith("suggest "));
    if(suggestion) reply.value=decodeText(suggestion.split(" ")[1]);
    const created=commands.find(c=>c.startsWith("created "));
    if(created){
        additions.push(Number(created.split(" ")[1]),draft.value);
        draft.value="";
        document.querySelector('[role="status"]').textContent="Task created";
    }
    const [moving,side,panel,...title]=info.split(" ");
    Object.assign(canvas.dataset,{moving,side,panel});
    canvas.setAttribute("aria-label",title.join(" "));
    const names=new Map();
    const seen=new Set();
    for(const command of commands) if(command.startsWith("button ")) {
        const [,id,,enabled,,checked,name]=command.split(" ");
        names.set(+id,[decodeText(name),+checked,+enabled]);
    }
    let depth=0;
    for(const command of commands) if(command.startsWith("hit ")) {
        const [,id,left,top,w,h]=command.split(" ").map(Number);
        seen.add(id);
        let node=nodes.get(id);
        const handle=id===5||id===6;
        if(!node) {
            node=id===700025 ? folder : id===700020 ? reply : id===taskField ? draft : id===field ? search : id===200003 ? address : document.createElement(handle||!id?"div":"button");
            if(id===dismiss) node.tabIndex=-1;
            if(handle){
                node.setAttribute("role","separator");
                node.setAttribute("aria-orientation","vertical");
                node.setAttribute("aria-label",id===5?"Sidebar width":"Panel width");
                node.onpointerdown=e=>{
                    if(e.button!==0 || pointer!=null) return;
                    pointer=e.pointerId;
                    node.setPointerCapture(pointer);
                    draw(id,e.clientX,1);
                };
                node.ondblclick=e=>draw(id,e.clientX,2);
            } else if(id && id!==field && id!==taskField && id!==700020 && id!==700025 && id!==200003) node.onclick=()=>draw(id);
            nodes.set(id,node);
            root.append(node);
        }
        if(names.has(id)) {
            const [label,checked,enabled]=names.get(id);
            node.disabled=!enabled;
            node.setAttribute("aria-label",label);
            if(checked>=0) node.setAttribute("aria-pressed",String(!!checked));
        }
        Object.assign(node.style,{left:left+"px",top:top+"px",width:w+"px",height:h+"px",zIndex:++depth});
    }
    for(const [id,node] of nodes) if(!seen.has(id)){
        node.remove();
        nodes.delete(id);
    }
    if(suggestion) reply.focus();
    if(seen.has(taskField) && (action===newTask || action===openTask || created || action>=320010 && action<400000)) draft.focus();
    const menu=state[23];
    if(menu && !oldMenu) previousTrigger=action;
    if(menu===palette && oldMenu!==menu) search.focus();
    if(menu && menu!==palette && (menu!==oldMenu || action===100031 || action===100032))
        nodes.get((menu===workspace?100010:100020)+state[25])?.focus();
    if(!menu && oldMenu) (nodes.get(previousTrigger) || nodes.get(1))?.focus();
    painter.present(commands.filter(c=>!c.startsWith("hit ") && !c.startsWith("created ") && !c.startsWith("inbox ") && !c.startsWith("suggest ")));
    if(+moving) pending=requestAnimationFrame(()=>draw());
}
window.onpointermove=e=>{if(pointer===e.pointerId) draw(7,e.clientX);};
window.onpointerup=window.onpointercancel=e=>{
    if(pointer===e.pointerId){pointer=null;draw(8);}
};
window.onblur=()=>{if(pointer!=null){pointer=null;draw(8);}};
window.onkeydown=e=>{
    if(e.isComposing || e.keyCode===229) return;
    if((e.metaKey||e.ctrlKey) && e.key.toLowerCase()==="k"){
        e.preventDefault();
        if(!e.repeat) draw(palette);
        return;
    }
    if(e.target===folder){
        if(e.key==="Escape" || e.key==="Enter") folder.blur();
        return;
    }
    if(e.target===reply){
        if(e.key==="Enter"){e.preventDefault();if(!e.repeat) draw(700006);}
        if(e.key==="Escape") reply.blur();
        return;
    }
    if(location.hash==="#tasks" && state[0]===1 && !state[2] && !state[23] && !e.metaKey && !e.ctrlKey && !e.altKey){
        const key=["ArrowLeft","ArrowRight","ArrowDown","ArrowUp","Home","End","Enter","a","d","l","u","Escape","j","k","1","2","3","4","5","6"].indexOf(e.key);
        if(e.key==="r" || e.key==="/"){e.preventDefault();reply.focus();return;}
        if(key>=0 && !(key===6 && e.target.tagName==="BUTTON")){
            e.preventDefault();document.activeElement.blur();draw(700000+key);return;
        }
    }
    if(e.target===draft){
        if(e.key==="Enter" || e.key==="Escape"){e.preventDefault();if(!e.repeat) draw(e.key==="Enter"?createTask:310010);}
        return;
    }
    if(location.hash==="#tasks" && state[0]===2 && !state[2] && !state[23] && !e.metaKey && !e.ctrlKey && !e.altKey && e.target.tagName!=="INPUT"){
        if(e.key==="n" || e.key==="c"){e.preventDefault();if(!e.repeat) draw(openTask);return;}
        const key=["j","k","ArrowDown","ArrowUp","Home","End","ArrowLeft","ArrowRight","Enter"," ","Escape","Delete","Backspace"].indexOf(e.key);
        if(key>=0 && !((key===8 || key===9) && e.target.tagName==="BUTTON")){
            e.preventDefault();
            if(key!==10) document.activeElement.blur();
            draw(310000+key);
            return;
        }
    }
    if(state[23]) {
        if(e.key==="Escape"){e.preventDefault();draw(dismiss);}
        if(e.key==="ArrowDown" || e.key==="ArrowUp"){
            e.preventDefault();
            draw(e.key==="ArrowDown"?100032:100031);
        }
        if(e.key==="Enter" && e.target===search){e.preventDefault();draw(100033);}
        if(e.key==="Tab"){
            const options=[...root.querySelectorAll('button:not([tabindex="-1"]),input')];
            const next=options.indexOf(document.activeElement)+(e.shiftKey?-1:1);
            e.preventDefault();
            options[(next+options.length)%options.length]?.focus();
        }
    } else if(e.key==="Escape" && state[2]){draw(4);nodes.get(1)?.focus();}
};
window.onwheel=e=>{
    if(location.hash==="#tasks" && (state[0]===2 || state[0]===1) && !state[2] && !state[23] && (canvas.clientWidth<680 || e.clientX>=+canvas.dataset.side))
        draw(state[0]===1?100037:100036,e.deltaY,Math.round(e.clientX));
    else if(!state[23] && e.clientX<+canvas.dataset.side && (canvas.clientWidth>=680 || state[2])) draw(100035,e.deltaY);
};
window.onhashchange=()=>{state=[];additions.length=0;draft.value="";reply.value="";folder.value="";inboxData="";draw();};
window.onresize=motion.onchange=()=>draw();
draw();
