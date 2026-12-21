import {createPainter,run} from "./browser.js";
const canvas=document.querySelector("canvas");
const button=document.querySelector("button");
const alert=document.querySelector("[role=alert]");
const motion=matchMedia("(prefers-reduced-motion: reduce)");
document.fonts.add(await new FontFace("KUI",'url("./LatinMedium.ttf")',{weight:"500"}).load());
const painter=createPainter(canvas,"500 14px KUI, system-ui");
const module=await WebAssembly.compileStreaming(fetch("./reveal.wasm"));
let attempt=1, start=performance.now(), pending;
function paint() {
    const stop=attempt===1 ? 1500 : 2100;
    const time=Math.min(stop,Math.floor(performance.now()-start));
    const [line,...commands]=run(module,[attempt,time,Number(motion.matches)]).trimEnd().split("\n");
    const [x,y,w,h,...words]=line.split(" ");
    const status=words.join(" ");
    painter.present(commands);
    canvas.dataset.state=status;
    canvas.setAttribute("aria-label",status+" · Studio");
    button.hidden=alert.hidden=status!=="Generation failed";
    Object.assign(button.style,{left:x+"px",top:y+"px",width:w+"px",height:h+"px"});
    if (time<stop) pending=requestAnimationFrame(paint);
}
button.onclick=()=>{
    if (button.hidden) return;
    cancelAnimationFrame(pending);
    attempt++;
    start=performance.now();
    paint();
};
paint();
