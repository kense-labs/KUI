import {bindPointer, createPainter, decodeText, run} from "./browser.js";
const encoder = new TextEncoder();
const face = new FontFace("KUI", 'url("./LatinMedium.ttf")', {weight:"500"});
document.fonts.add(await face.load());
const binary = await fetch("./story.wasm").then(r => r.arrayBuffer());
const module = await WebAssembly.compile(binary);
const group = document.querySelector("main");
const canvas = document.querySelector("canvas");
const painter = createPainter(canvas, "500 14px KUI, system-ui");
let state = [0, 0, 0, 0, 0, 0, 0, -2000, 0, 0, 0, 0, 0, -2000, 0, 0, 0, -2000, 0];
let contacts = [];
let tick = 0;
const reduced = matchMedia("(prefers-reduced-motion: reduce)");
reduced.onchange = () => frame(0);
let x = -1, y = -1;
const streaming = typeof WebAssembly.Suspending === "function" &&
                  typeof WebAssembly.promising === "function";
canvas.dataset.runtime = streaming ? "stream" : "command";
let wake;
const queue = [];
function receive() {
    if (queue.length) return queue.shift();
    return new Promise(resolve => { wake = resolve; });
}
function frame(event, wheel = 0) {
    const width = canvas.clientWidth, height = canvas.clientHeight;
    if (!width || !height) return;
    const motion = [Math.floor(performance.now()), Number(reduced.matches)];
    if (!streaming) {
        paint(run(module, [...state.slice(0, 5), event, x, y, width, height, Math.round(state[5]*1000), wheel, ...motion, state[6], state[7], ...state.slice(9), state[8], ...contacts]));
        return;
    }
    const line = encoder.encode([event, x, y, width, height, wheel, ...motion].join(" ") + "\n");
    if (wake) {
        wake(line);
        wake = undefined;
    } else queue.push(line);
}
// DOM controls expose names and activation to assistive technology.
const buttons = new Map();
function semantics(line) {
    const [, id, focusable, enabled, busy, checked, ...name] = line.split(" ");
    let button = buttons.get(id);
    if (!button) {
        button = document.createElement("button");
        button.id = "control-" + id;
        button.tabIndex = -1;
        button.onclick = () => frame(7, Number(id));
        buttons.set(id, button);
        document.getElementById("controls").append(button);
    }
    const label = decodeText(name[0]);
    if (button.textContent !== label) button.textContent = label;
    button.disabled = focusable === "0";
    button.setAttribute("aria-disabled", String(enabled === "0"));
    button.setAttribute("aria-busy", String(busy === "1"));
    if (checked !== "-1") {
        button.setAttribute("role", "switch");
        button.setAttribute("aria-checked", String(checked === "1"));
    } else {
        button.removeAttribute("role");
        button.removeAttribute("aria-checked");
    }
    return id;
}
function paint(output) {
    if (output === "reuse\n") return;
    const [header, ...commands] = output.trimEnd().split("\n");
    state = header.split(" ").map(Number);
    contacts = [];
    while (commands[0]?.startsWith("touch ")) {
        const [,kind,...values] = commands.shift().split(" ").map(Number);
        if (kind === 0) {
            canvas.dataset.gesture = values.slice(0,5).join(",");
            contacts.push(...values.slice(5));
        } else contacts.push(...values);
    }
    const seen = new Set();
    for (const command of commands) {
        if (command.startsWith("button ")) seen.add(semantics(command));
    }
    for (const [id, button] of buttons) {
        if (!seen.has(id)) {
            button.remove();
            buttons.delete(id);
        }
    }
    const detail = commands.filter(line=>line.startsWith("inspect"));
    if (detail.length) {
        canvas.dataset.inspection = detail.join("\n");
        console.table(detail.slice(0,-1).map(line=>{
            const [,id,parent,x,y,w,h,left,top,width,height,offset,limit]=line.split(" ").map(Number);
            return {id,parent,x,y,w,h,left,top,width,height,offset,limit};
        }));
        console.log("Nodes, targets, commands, scene bytes",detail.at(-1).split(" ").slice(1));
    }
    painter.present(detail.length ? commands.slice(detail.length) : commands);
    if (state[2]) group.setAttribute("aria-activedescendant", "control-" + state[2]);
    else group.removeAttribute("aria-activedescendant");
    canvas.dataset.state = state.join(",");
    if (state[8] < 0 && tick) {
        cancelAnimationFrame(tick);
        tick = 0;
    } else if (state[8] >= 0 && !tick) {
        tick = requestAnimationFrame(wakeScheduler);
    }
}
function wakeScheduler() {
    tick = 0;
    if (state[8] < 0) return;
    if (performance.now() < state[8]) tick = requestAnimationFrame(wakeScheduler);
    else frame(0);
}
bindPointer(canvas,group,(event,px,py,wheel) => {
    x=px;
    y=py;
    frame(event,event >= 10 ? wheel >>> 0 : wheel);
});
group.onkeyup = e => {
    if (e.key === "Enter" || e.key === " ") frame(8);
};
group.onkeydown = e => {
    if (e.key === "F2") {
        frame(9);
        e.preventDefault();
        return;
    }
    if (e.key === "Tab" && state[2]) {
        const order = [...buttons.values()].filter(b => !b.disabled);
        const boundary = e.shiftKey ? order[0] : order.at(-1);
        if (boundary?.id === "control-" + state[2]) return;
    }
    if (e.key === "Tab") frame(e.shiftKey ? 4 : 3);
    else if (e.key === "Enter" || e.key === " ") {
        if (!e.repeat) frame(5);
    } else return;
    e.preventDefault();
};
if (streaming) run(module, [], receive, paint).catch(error => { throw error; });
new ResizeObserver(() => frame(0)).observe(canvas);
frame(0);
