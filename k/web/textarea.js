import {createLineMeter} from "./geometry.js";
import {createPainter, dictionaryBreaks, runMeasured} from "./browser.js";

const input=document.querySelector("textarea");
const grip=document.getElementById("grip");
const canvas=document.querySelector("canvas");
document.fonts.add(await new FontFace("KUI",'url("./LatinMedium.ttf")',{weight:"500"}).load());
const font="500 14px KUI, system-ui";
const measure=createLineMeter(font);
const painter=createPainter(canvas,font);
const module=await WebAssembly.compileStreaming(fetch("./textarea.wasm"));
const scaled=x=>Math.round(x*1000);
let value, plan, edges, direction;
let anchor=0,cursor=0,upstream=0,scroll=0,height=110,preferred=-1;
let previous=0,next=0;

function rowGeometry(rows,offsets,cache) {
    const bytes=new Uint8Array((offsets.length-1)*8);
    for (const row of rows.trim().split("\n")) {
        if (row[0]==="s") continue; // measured by its run records below
        const override=row[0]==="R" || row[0]==="L";
        const rtl=row[0].toLowerCase()==="r";
        const [a,b]=row.slice(1).split(" ").map(Number);
        if (b<=a) continue;
        const prefix=override?(rtl?"\u202e":"\u202d"):"";
        const text=prefix+value.slice(offsets[a],offsets[b]);
        const units=offsets.slice(a,b+1).map(x=>x-offsets[a]+prefix.length);
        // Shaping is line-local. Reuse identical ranges even if earlier
        // breaks moved them to another position in the same paragraph.
        const key=row[0]+units.join(",")+"|"+text;
        if (!cache.has(key)) {
            const encoded=measure(text,units,rtl);
            cache.set(key,Uint8Array.from(atob(encoded),c=>c.charCodeAt(0)));
        }
        bytes.set(cache.get(key),a*8);
    }
    return btoa(String.fromCharCode(...bytes));
}
function selection() {
    return input.selectionDirection==="backward" ?
        [input.selectionEnd,input.selectionStart] : [input.selectionStart,input.selectionEnd];
}
function paint(action="paint",x=0,y=0,extend=false) {
    if (input.classList.contains("composing")) return;
    const [a,b]=selection();
    if (value!==input.value || direction!==input.dir || anchor!==a || cursor!==b) {
        preferred=-1;
        upstream=Number(b>0);
        anchor=a;
        cursor=b;
    }
    if (value!==input.value || direction!==input.dir) {
        direction=input.dir;
        value=input.value;
        plan=edges="";
    }
    let units,cache;
    const trace=runMeasured(module,[value,plan,edges,anchor,cursor,upstream,
        Number(document.activeElement===input),scaled(scroll),scaled(height),scaled(preferred),
        action,scaled(x),scaled(y),Number(extend),direction],request=>{
        if (request==="dictionary\n") return dictionaryBreaks(value);
        if (!units) {
            const [positions,hard]=request.split("\n-\n");
            units=positions.split("\n").map(Number);
            cache=new Map();
            plan=hard;
        } else plan=request;
        // Uppercase records carry per-run metrics inside a contextual
        // row. K translates them to visual origins on both fresh and cached frames.
        edges=rowGeometry(plan,units,cache);
        plan=plan.replace(/^[RL].*\n/gm,"");
        return edges;
    });
    const [state,neighbors,...commands]=trace.trimEnd().split("\n");
    [anchor,cursor,upstream,scroll,height,preferred]=state.split(" ").map(Number);
    [previous,next]=neighbors.split(" ").map(Number);
    if (a!==anchor || b!==cursor)
        input.setSelectionRange(Math.min(anchor,cursor),Math.max(anchor,cursor),cursor<anchor?"backward":"forward");
    input.style.height=height+"px";
    input.scrollTop=scroll;
    grip.style.top=(36+height)+"px";
    grip.setAttribute("aria-valuenow",String(height));
    canvas.dataset.state=state;
    painter.present(commands);
}
input.onfocus=input.onblur=()=>paint();
input.oninput=()=>paint("reveal");
document.addEventListener("selectionchange",()=>{
    const [a,b]=selection();
    if (a!==anchor || b!==cursor) paint("reveal");
});
input.addEventListener("compositionstart",()=>input.classList.add("composing"));
input.addEventListener("compositionend",()=>{input.classList.remove("composing");paint("reveal");});
input.onbeforeinput=event=>{
    if (event.isComposing || input.selectionStart!==input.selectionEnd) return;
    if (!["deleteContentBackward","deleteContentForward"].includes(event.inputType)) return;
    paint();
    input.setSelectionRange(event.inputType==="deleteContentBackward"?previous:cursor,
                            event.inputType==="deleteContentForward"?next:cursor);
};
input.onkeydown=event=>{
    if (event.isComposing || event.altKey || event.metaKey || event.ctrlKey || !event.key.startsWith("Arrow")) return;
    event.preventDefault();
    paint(event.key,0,0,event.shiftKey);
};
input.onwheel=event=>{event.preventDefault();paint("scroll",0,event.deltaY);};
function point(event,extend) {
    const rect=canvas.getBoundingClientRect();
    paint(event.type==="pointerdown"?"point":"drag",event.clientX-rect.left,event.clientY-rect.top,extend);
}
input.onpointerdown=event=>{
    if (event.button!==0 || input.classList.contains("composing")) return;
    event.preventDefault();
    input.focus();
    input.setPointerCapture(event.pointerId);
    point(event,event.shiftKey);
};
input.onpointermove=event=>{
    if (input.hasPointerCapture(event.pointerId)) point(event,true);
};
let origin,initial;
grip.onpointerdown=event=>{
    if (event.button!==0) return;
    event.preventDefault();
    grip.setPointerCapture(event.pointerId);
    origin=event.clientY;
    initial=height;
};
grip.onpointermove=event=>{
    if (grip.hasPointerCapture(event.pointerId)) paint("resize",initial,event.clientY-origin);
};
grip.onlostpointercapture=()=>paint();
grip.onkeydown=event=>{
    const delta={ArrowUp:10,ArrowDown:-10,Home:-150,End:150}[event.key];
    if (delta===undefined) return;
    event.preventDefault();
    paint("resize",height,delta);
    paint();
};
new MutationObserver(()=>paint("reveal")).observe(input,{attributes:true,attributeFilter:["dir"]});
paint();
