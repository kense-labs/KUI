import {createPainter,run} from "./browser.js";
const canvas=document.querySelector("canvas"), button=document.querySelector("button");
const motion=matchMedia("(prefers-reduced-motion: reduce)");
document.fonts.add(await new FontFace("KUI",'url("./LatinMedium.ttf")',{weight:"500"}).load());
const painter=createPainter(canvas,"500 14px KUI, system-ui");
const module=await WebAssembly.compileStreaming(fetch("./counter.wasm"));
const ctx=canvas.getContext("2d");
const widths=["0",",",".","−","$","Balance"].map(s=>{
    ctx.font="500 "+(s==="Balance"?12:30)+"px KUI, system-ui";
    return Math.round(ctx.measureText(s).width*64);
});
let initial=0, reveal=1, events=[], pending;
const start=performance.now();
const now=()=>Math.floor(performance.now()-start);
function paint(){
    cancelAnimationFrame(pending);
    const args=[now(),+motion.matches,...widths,initial,reveal,...events];
    const [line,...commands]=run(module,args).trimEnd().split("\n");
    const [active,index,...description]=line.split(" ");
    painter.present(commands);
    canvas.setAttribute("aria-label",description.join(" "));
    canvas.dataset.active=active;
    if (+active) pending=requestAnimationFrame(paint);
    else {
        initial=+index;
        reveal=0;
        events=[];
    }
}
button.onclick=()=>{ events.push(now()); paint(); };
motion.onchange=paint;
paint();
button.disabled=false;
