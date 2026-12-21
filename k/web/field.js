import {createPainter, run} from "./browser.js";

import {createLineMeter} from "./geometry.js";

const input = document.querySelector("input");
const canvas = document.querySelector("canvas");
const face = new FontFace("KUI", 'url("./LatinMedium.ttf")', {weight:"500"});
document.fonts.add(await face.load());
const font = "500 14px KUI, system-ui";
const measure = createLineMeter(font);
const painter = createPainter(canvas, font);
const module = await WebAssembly.compile(await fetch("./field.wasm").then(r=>r.arrayBuffer()));
let offset = 0;
let value;
let geometry, direction, rtl;
function paint() {
    if (input.classList.contains("composing")) return;
    if (value !== input.value || direction !== input.dir) {
        direction = input.dir;
        value = input.value;
        const [base,...boundaries] = run(module,[value,direction]).trim().split("\n").map(Number);
        rtl = base===1;
        geometry = measure(value,boundaries,rtl);
    }
    const backward = input.selectionDirection === "backward";
    const anchor = backward ? input.selectionEnd : input.selectionStart;
    const cursor = backward ? input.selectionStart : input.selectionEnd;
    const output = run(module,[value, anchor, cursor, Number(input === document.activeElement),
                               Math.round(offset*1000), -1, -1, geometry,direction]);
    const [state,neighbors,...commands] = output.trimEnd().split("\n");
    input.dataset.neighbors = neighbors;
    offset = Number(state.split(" ")[2]);
    input.scrollLeft = rtl ? Math.min(0,Math.max(0,offset)-input.scrollWidth+input.clientWidth) : offset;
    canvas.dataset.state = state;
    painter.present(commands);
}
function acceptsText(event) {
    const types = event.dataTransfer.types;
    return types.includes("text/plain") && !types.includes("Files") &&
        !input.classList.contains("composing") && !input.disabled && !input.readOnly;
}
input.ondragover = event => {
    event.preventDefault();
    event.dataTransfer.dropEffect = acceptsText(event) ? "copy" : "none";
};
input.ondrop = event => {
    event.preventDefault();
    if (!acceptsText(event)) return;
    const text = event.dataTransfer.getData("text/plain");
    if (!text || /[\x00\r\n]/.test(text) || input.value.length + text.length > input.maxLength) return;
    paint();
    const rect = canvas.getBoundingClientRect();
    const x = Math.round((event.clientX - rect.left) * 1000);
    const y = Math.round((event.clientY - rect.top) * 1000);
    if (x < 0) return;
    const at = Number(run(module, [value, 0, 0, 1, Math.round(offset*1000), x, y, geometry,direction]));
    if (!Number.isInteger(at) || at < 0 || at > value.length) return;
    input.focus();
    input.setSelectionRange(at, at);
    // Keep the native undo stack where insertText is available.
    if (!document.execCommand?.("insertText", false, text)) {
        input.setRangeText(text, at, at, "end");
        input.dispatchEvent(new InputEvent("input", {bubbles:true, inputType:"insertFromDrop", data:text}));
    }
    paint();
};
input.onbeforeinput = e => {
    if (e.isComposing || input.selectionStart !== input.selectionEnd) return;
    const backward = e.inputType === "deleteContentBackward";
    if (!backward && e.inputType !== "deleteContentForward") return;
    paint();
    const [prev,next] = input.dataset.neighbors.split(" ").map(Number);
    const pos = input.selectionStart;
    input.setSelectionRange(backward ? prev : pos, backward ? pos : next);
};
input.addEventListener("compositionstart", () => input.classList.add("composing"));
input.addEventListener("compositionend", () => {
    input.classList.remove("composing");
    paint();
});
input.oninput = input.onfocus = input.onblur = input.onselect = document.onselectionchange = paint;
new MutationObserver(paint).observe(input,{attributes:true,attributeFilter:["dir"]});
paint();
